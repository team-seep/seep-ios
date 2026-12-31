import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import * as functions from 'firebase-functions/v1';
import { logger } from 'firebase-functions';

import { loadCheerLink, makeSenderId, senderId, sendCheer, SENDER_COOKIE } from './cheer.js';
import { renderCheerPage } from './cheerPage.js';
import { DELETED_USERS, eraseUserData } from './eraseUserData.js';
import { loadInvite, pageLanguage, renderInvitePage } from './invitePage.js';
import { joinTogether as join, leaveTogether as leave, TogetherError } from './together.js';
import { cleanupWishPhoto } from './wishPhotoCleanup.js';

initializeApp();

// Auth 사용자 삭제 트리거는 1세대(v1)에만 있다. 앱이 계정 삭제(Auth deleteUser)를 하면 불린다 (GH-93 R-29)
// 리전은 Storage 버킷과 같은 us-central1 (R-5)
export const eraseDeletedUser = functions
  .region('us-central1')
  .runWith({ timeoutSeconds: 300, memory: '256MB', failurePolicy: true })
  .auth.user()
  .onDelete(async (user) => {
    const result = await eraseUserData({
      db: getFirestore(),
      bucket: getStorage().bucket(),
      uid: user.uid,
    });
    logger.info('탈퇴 사용자 데이터 삭제', { uid: user.uid, ...result });
  });

// 위시를 지우거나 사진(위시 사진·나머지 사진 GH-206·이룬 날 사진 GH-153)을 바꾸면 Storage의 예전 사진을 지운다 (GH-93 R-42). 앱은 이 일을 하지 않는다:
// 오프라인 기기·옛 앱 버전과 상관없이 서버 한 곳에서 처리한다. TTL로 문서가 지워질 때(onDelete)는 사진이 이미 지워져 있다
export const cleanupWishPhotoOnUpdate = functions
  .region('us-central1')
  .runWith({ timeoutSeconds: 60, memory: '256MB', failurePolicy: true })
  .firestore.document('wishes/{wishId}')
  .onUpdate(async (change) => {
    const paths = await cleanupWishPhoto({
      bucket: getStorage().bucket(),
      before: change.before.data(),
      after: change.after.data(),
    });
    if (paths.length > 0) logger.info('위시 사진 정리', { paths });
  });

// ---- 같이 이루기 (GH-201) ----

/** 부른 사람의 uid. 로그인하지 않았거나 탈퇴한 계정(ID 토큰이 최대 1시간 남는다)이면 막는다 */
async function callerUid(context) {
  const uid = context.auth?.uid;
  if (!uid) throw new functions.https.HttpsError('unauthenticated', 'sign-in');
  if ((await getFirestore().collection(DELETED_USERS).doc(uid).get()).exists) {
    throw new functions.https.HttpsError('permission-denied', 'deleted');
  }
  return uid;
}

/** 앱이 읽는 오류로 바꾼다 */
function callableError(error) {
  if (!(error instanceof TogetherError)) return error;
  // 막혔다는 것은 상대에게 알리지 않는다
  const reason = error.reason === 'blocked' ? 'not-found' : error.reason;
  return new functions.https.HttpsError('failed-precondition', reason, { reason });
}

// 초대 수락: 멤버를 늘리는 유일한 길. 앱은 details.reason 으로 안내 문구를 고른다
export const joinTogether = functions
  .region('us-central1')
  .runWith({ timeoutSeconds: 30, memory: '256MB' })
  .https.onCall(async (data, context) => {
    const uid = await callerUid(context);
    try {
      return await join({ db: getFirestore(), uid, token: data?.token, name: data?.name });
    } catch (error) {
      throw callableError(error);
    }
  });

// 그만 같이 하기·초대 취소
export const leaveTogether = functions
  .region('us-central1')
  .runWith({ timeoutSeconds: 30, memory: '256MB' })
  .https.onCall(async (data, context) => {
    const uid = await callerUid(context);
    try {
      return await leave({ db: getFirestore(), uid, sharedWishId: data?.sharedWishId, onlyIfAlone: data?.onlyIfAlone === true });
    } catch (error) {
      throw callableError(error);
    }
  });

// 앱이 없는 사람이 여는 초대 페이지 (Hosting `/t/**` → 여기). App Check 를 강제하면 웹페이지가 Firestore 를 직접 못 읽어 서버가 그린다
export const togetherInvitePage = functions
  .region('us-central1')
  .runWith({ timeoutSeconds: 30, memory: '256MB' })
  .https.onRequest(async (request, response) => {
    const token = request.path.split('/').filter(Boolean).pop();
    const invite = await loadInvite({ db: getFirestore(), token });
    response
      .status(invite ? 200 : 404)
      .set('Cache-Control', 'private, no-store')
      .type('html')
      .send(renderInvitePage({
        invite,
        token,
        language: pageLanguage(request.get('accept-language')),
        scheme: process.env.GCLOUD_PROJECT === 'seep-ios' ? 'seep' : 'seep-dev',
      }));
  });

// ---- 응원 링크 (GH-196) ----

const ONE_YEAR = 365 * 24 * 60 * 60;

// 친구가 앱·로그인 없이 싶 하나를 보고 응원을 누르는 페이지 (Hosting `/c/**` → 여기). 초대 페이지처럼 App Check 때문에 서버가 그린다.
// 누르면(POST) 응원을 쓰고 같은 주소로 돌려보낸다. 새로고침해도 다시 보내지지 않는다
export const cheerPage = functions
  .region('us-central1')
  // 누구나 부를 수 있는 쓰기라 폭주해도 비용이 커지지 않게 동시 실행을 묶는다
  .runWith({ timeoutSeconds: 30, memory: '256MB', maxInstances: 10 })
  .https.onRequest(async (request, response) => {
    const linkId = request.path.split('/').filter(Boolean).pop() ?? '';
    const sender = senderId(request.get('cookie'));
    response.set({
      'Cache-Control': 'private, no-store',
      'Content-Security-Policy': "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
      'Referrer-Policy': 'no-referrer',
      'X-Content-Type-Options': 'nosniff',
    });
    if (request.method === 'POST') {
      const newSender = sender ?? makeSenderId();
      const isSent = await sendCheer({ db: getFirestore(), linkId, sender: newSender, kind: request.body?.kind });
      if (isSent) {
        // 에뮬레이터는 http 라 Safari 가 Secure 쿠키를 버린다
        const secure = process.env.FUNCTIONS_EMULATOR ? '' : '; Secure';
        response.set('Set-Cookie', `${SENDER_COOKIE}=${newSender}; Path=/c; Max-Age=${ONE_YEAR}; HttpOnly; SameSite=Lax${secure}`);
      }
      response.redirect(303, `/c/${encodeURIComponent(linkId)}`);
      return;
    }
    const page = await loadCheerLink({ db: getFirestore(), linkId, sender });
    response
      .status(page ? 200 : 404)
      .type('html')
      .send(renderCheerPage({ page, linkId, language: pageLanguage(request.get('accept-language')) }));
  });

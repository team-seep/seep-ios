import { randomBytes } from 'node:crypto';

import { FieldValue } from 'firebase-admin/firestore';

// 응원 링크 (GH-196, 설계 §4.3). 사본(cheerLinks)은 주인 앱이 쓰고, 응원은 여기서만 쓴다 — 규칙은 앱이 응원 수를 바꾸는 것을 막는다
export const CHEER_LINKS = 'cheerLinks';
export const CHEERS = 'wishCheers';
/** Hosting 은 함수에 이 이름의 쿠키만 넘긴다 */
export const SENDER_COOKIE = '__session';
const LINK_ID = /^[A-Za-z0-9]{22}$/;
const SENDER_ID = /^[a-f0-9]{32}$/;

export function makeSenderId() {
  return randomBytes(16).toString('hex');
}

/** 쿠키의 보낸 사람 id. 없거나 우리가 만든 꼴이 아니면 null (문서 id 로 쓰므로 그대로 믿지 않는다) */
export function senderId(cookieHeader) {
  const pair = (cookieHeader ?? '').split(';').map((part) => part.trim()).find((part) => part.startsWith(`${SENDER_COOKIE}=`));
  const value = pair?.slice(SENDER_COOKIE.length + 1) ?? '';
  return SENDER_ID.test(value) ? value : null;
}

/** 지금 누를 수 있는 응원: 이루기 전 힘내요·할 수 있어요, 이룬 뒤 축하해요 */
export function cheerKinds(link) {
  return link.finishedDate ? ['congrats'] : ['cheer', 'cando'];
}

function isOpen(snapshot) {
  return snapshot.exists && snapshot.get('revokedAt') == null;
}

/** 링크로 보일 사본과 이 사람이 누른 응원. 없거나 끊긴 링크면 null */
export async function loadCheerLink({ db, linkId, sender }) {
  if (!LINK_ID.test(linkId ?? '')) return null;
  const link = await db.collection(CHEER_LINKS).doc(linkId).get();
  if (!isOpen(link)) return null;
  const mine = sender ? await db.collection(CHEERS).doc(`${linkId}_${sender}`).get() : null;
  return { link: link.data(), myKind: mine?.exists ? mine.get('kind') : null };
}

/**
 * 응원 한 번. 한 사람은 링크마다 하나이고, 다시 누르면 종류만 바뀐다.
 * 응원과 링크의 합계를 한 트랜잭션에서 맞춘다. 끊긴 링크나 지금 누를 수 없는 종류면 아무것도 쓰지 않고 false
 */
export async function sendCheer({ db, linkId, sender, kind }) {
  if (!LINK_ID.test(linkId ?? '') || !SENDER_ID.test(sender ?? '')) return false;
  const linkRef = db.collection(CHEER_LINKS).doc(linkId);
  const cheerRef = db.collection(CHEERS).doc(`${linkId}_${sender}`);
  return db.runTransaction(async (tx) => {
    const [link, cheer] = await tx.getAll(linkRef, cheerRef);
    if (!isOpen(link) || !cheerKinds(link.data()).includes(kind)) return false;
    const previous = cheer.exists ? cheer.get('kind') : null;
    if (previous === kind) return true;
    const now = FieldValue.serverTimestamp();
    tx.set(cheerRef, {
      linkId,
      ownerUid: link.get('ownerUid'),
      kind,
      createdAt: previous ? cheer.get('createdAt') : now,
      updatedAt: now,
    });
    tx.update(linkRef, {
      [`cheers.${kind}`]: FieldValue.increment(1),
      ...(previous ? { [`cheers.${previous}`]: FieldValue.increment(-1) } : {}),
      lastCheerAt: now,
    });
    return true;
  });
}

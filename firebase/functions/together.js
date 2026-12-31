import { FieldValue } from 'firebase-admin/firestore';

// 같이 이루기 (GH-201, 설계 §4.2). 공유 사본의 멤버는 여기서만 바꾼다 — 규칙은 앱이 memberUids를 바꾸는 것을 막는다
export const SHARED_WISHES = 'sharedWishes';
export const SHARED_STEPS = 'sharedWishSteps';
/** 둘의 한마디 (GH-223): 남겼다는 표시와 글. id 는 `{sharedWishId}_{uid}` */
export const SHARED_NOTES = 'sharedWishNotes';
export const SHARED_NOTE_TEXTS = 'sharedWishNoteTexts';
export const INVITES = 'togetherInvites';
export const BLOCKS = 'togetherBlocks';
export const MAX_MEMBERS = 2;
export const MAX_NAME_LENGTH = 10;
const TOKEN = /^[A-Za-z0-9]{22}$/;

/** 거부한 이유. reason: invalid-name · not-found · expired · used · full · own-invite · blocked */
export class TogetherError extends Error {
  constructor(reason) {
    super(reason);
    this.reason = reason;
  }
}

/** 앱 DB의 Date와 같은 값(2001-01-01 기준 초) */
function referenceSeconds(date) {
  return date.getTime() / 1000 - 978_307_200;
}

/** 초대를 받아 멤버가 된다. 사본·단계·초대를 한 트랜잭션으로 바꾸고, 앱이 바로 그릴 수 있게 사본과 단계를 돌려준다 */
export async function joinTogether({ db, uid, token, name, now = new Date() }) {
  const memberName = typeof name === 'string' ? name.trim() : '';
  // 앱(Swift)은 글자(grapheme) 수로, 규칙은 코드 포인트로 센다. 이모지 이름이 여기서만 막히지 않게 코드 포인트로 본다
  if (memberName.length === 0 || [...memberName].length > MAX_NAME_LENGTH) throw new TogetherError('invalid-name');
  if (typeof token !== 'string' || !TOKEN.test(token)) throw new TogetherError('not-found');

  return db.runTransaction(async (tx) => {
    const inviteRef = db.collection(INVITES).doc(token);
    const invite = await tx.get(inviteRef);
    if (!invite.exists) throw new TogetherError('not-found');
    const inviterUid = invite.get('inviterUid');
    if (inviterUid === uid) throw new TogetherError('own-invite');

    const sharedRef = db.collection(SHARED_WISHES).doc(invite.get('sharedWishId'));
    const shared = await tx.get(sharedRef);
    if (!shared.exists) throw new TogetherError('not-found');
    const members = shared.get('memberUids');
    const steps = await tx.get(db.collection(SHARED_STEPS).where('sharedWishId', '==', sharedRef.id));
    // 응답을 못 받고 다시 누른 경우: 이미 들어와 있으면 같은 결과를 돌려준다
    if (members.includes(uid)) return result(shared.id, shared.data(), steps);

    if (members.length >= MAX_MEMBERS) throw new TogetherError('full');
    if (invite.get('usedAt')) throw new TogetherError('used');
    if (invite.get('expiresAt').toMillis() <= now.getTime()) throw new TogetherError('expired');
    // 초대한 사람이 이미 나갔으면 그 초대로는 들어올 수 없다
    if (!members.includes(inviterUid)) throw new TogetherError('not-found');
    for (const member of members) {
      const [mine, theirs] = await tx.getAll(
        db.collection(BLOCKS).doc(`${uid}_${member}`),
        db.collection(BLOCKS).doc(`${member}_${uid}`),
      );
      if (mine.exists || theirs.exists) throw new TogetherError('blocked');
    }

    const memberUids = [...members, uid];
    const memberNames = { ...shared.get('memberNames'), [uid]: memberName };
    const stamp = { serverUpdatedAt: FieldValue.serverTimestamp() };
    tx.update(sharedRef, { memberUids, memberNames, leftAt: null, ...stamp });
    steps.docs.forEach((step) => tx.update(step.ref, { memberUids, ...stamp }));
    tx.update(inviteRef, { usedAt: FieldValue.serverTimestamp() });
    return result(shared.id, { ...shared.data(), memberUids, memberNames, leftAt: null }, steps);
  });
}

/**
 * 멤버에서 뺀다. 남은 사람이 없으면 사본·단계·초대를 지운다(초대 취소도 이 길). 이미 멤버가 아니면 아무것도 하지 않는다.
 * 두 사람의 한마디(표시·글)도 지운다 — 다음에 초대받은 사람에게 예전 글이 보이면 안 된다. 소감 원본은 각자의 위시에 남는다 (GH-223).
 * `erasesIdentity`(탈퇴)면 체크에 남은 uid도 지운다. `onlyIfAlone`(초대 취소)이면 그사이 상대가 들어왔을 때 full 로 거부한다
 */
export async function leaveTogether({ db, uid, sharedWishId, erasesIdentity = false, onlyIfAlone = false, now = new Date() }) {
  if (typeof sharedWishId !== 'string' || !/^[A-Za-z0-9-]{1,64}$/.test(sharedWishId)) return { left: false, deleted: false };
  return db.runTransaction(async (tx) => {
    const ref = db.collection(SHARED_WISHES).doc(sharedWishId);
    const shared = await tx.get(ref);
    if (!shared.exists || !shared.get('memberUids').includes(uid)) return { left: false, deleted: false };
    if (onlyIfAlone && shared.get('memberUids').length > 1) throw new TogetherError('full');
    const steps = await tx.get(db.collection(SHARED_STEPS).where('sharedWishId', '==', sharedWishId));
    const invites = await tx.get(db.collection(INVITES).where('sharedWishId', '==', sharedWishId));

    for (const member of shared.get('memberUids')) {
      for (const name of [SHARED_NOTES, SHARED_NOTE_TEXTS]) tx.delete(db.collection(name).doc(`${sharedWishId}_${member}`));
    }
    const memberUids = shared.get('memberUids').filter((member) => member !== uid);
    if (memberUids.length === 0) {
      [...steps.docs, ...invites.docs].forEach((doc) => tx.delete(doc.ref));
      tx.delete(ref);
      return { left: true, deleted: true };
    }

    const stamp = { serverUpdatedAt: FieldValue.serverTimestamp() };
    const memberNames = { ...shared.get('memberNames') };
    delete memberNames[uid];
    const update = { memberUids, memberNames, leftAt: referenceSeconds(now), ...stamp };
    if (shared.get('ownerUid') === uid) [update.ownerUid] = memberUids;
    // 나간 사람의 표시가 남으면 남은 사람이 이뤘을 때 새 상대에게 알릴 수 없다
    if (shared.get('finishedByUid') === uid) Object.assign(update, { finishedByUid: null, finishedAt: null });
    tx.update(ref, update);
    steps.docs.forEach((step) => {
      const erased = erasesIdentity && step.get('checkedByUid') === uid ? { checkedByUid: null } : {};
      tx.update(step.ref, { memberUids, ...erased, ...stamp });
    });
    // 나간 사람이 보낸 초대는 더 쓸 수 없다
    invites.docs.filter((invite) => invite.get('inviterUid') === uid).forEach((invite) => tx.delete(invite.ref));
    return { left: true, deleted: false };
  });
}

/** 탈퇴: 같이 하던 사본에서 나를 빼고, 내 초대와 차단(내가 한 것·나를 가리키는 것)을 지운다 */
export async function eraseTogetherData({ db, uid }) {
  const copies = await db.collection(SHARED_WISHES).where('memberUids', 'array-contains', uid).get();
  let deleted = 0;
  let detached = 0;
  for (const copy of copies.docs) {
    const result = await leaveTogether({ db, uid, sharedWishId: copy.id, erasesIdentity: true });
    if (result.deleted) deleted += 1;
    else if (result.left) detached += 1;
  }
  // 전에 그만 같이 한 사본에도 체크한 사람으로 uid가 남아 있다
  const marks = await db.collection(SHARED_STEPS).where('checkedByUid', '==', uid).get();
  if (marks.size > 0) {
    const writer = db.bulkWriter();
    marks.docs.forEach((step) => writer.update(step.ref, { checkedByUid: null, serverUpdatedAt: FieldValue.serverTimestamp() }));
    await writer.close();
    detached += marks.size;
  }
  const leftovers = [
    db.collection(INVITES).where('inviterUid', '==', uid),
    db.collection(BLOCKS).where('blockerUid', '==', uid),
    db.collection(BLOCKS).where('blockedUid', '==', uid),
  ];
  for (const query of leftovers) {
    const snapshot = await query.get();
    const writer = db.bulkWriter();
    snapshot.docs.forEach((doc) => writer.delete(doc.ref));
    await writer.close();
    deleted += snapshot.size;
  }
  return { deleted, detached };
}

const SHARED_FIELDS = ['title', 'emoji', 'category', 'date', 'deadlineKind', 'finishedByUid', 'finishedAt', 'leftAt', 'updatedAt', 'deletedAt', 'memberUids', 'memberNames'];
const STEP_FIELDS = ['sharedWishId', 'title', 'isDone', 'doneAt', 'checkedByUid', 'order', 'updatedAt', 'deletedAt'];

function pick(data, fields) {
  return Object.fromEntries(fields.map((field) => [field, data[field] ?? null]));
}

function result(id, shared, steps) {
  return {
    sharedWish: { id, ...pick(shared, SHARED_FIELDS) },
    steps: steps.docs.map((step) => ({ id: step.id, ...pick(step.data(), STEP_FIELDS) })),
  };
}

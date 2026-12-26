// GH-201 같이 이루기 규칙 (TC-1·4·12). 공유 사본은 멤버만, 멤버 변경은 Function만
import { after, before, beforeEach, describe, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, Timestamp, updateDoc, where, writeBatch,
} from 'firebase/firestore';

const TOKEN = 'AbCdEfGhIjKlMnOpQrStUv';
const DAY = 24 * 60 * 60 * 1000;
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-seep-together',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const as = (uid) => env.authenticatedContext(uid).firestore();

function sharedWish(uid, extra = {}) {
  return {
    ownerUid: uid, memberUids: [uid], memberNames: { [uid]: '민준' }, title: '제주에서 한 달 살기', emoji: '🌴',
    category: 'category_want_to_go', date: 800_000_000, deadlineKind: 'date', finishedByUid: null, finishedAt: null,
    updatedAt: 1, deletedAt: null, serverUpdatedAt: serverTimestamp(), schemaVersion: 'v24', ...extra,
  };
}

function step(uid, extra = {}) {
  return {
    sharedWishId: 's1', memberUids: [uid], title: '숙소 예약', isDone: 0, doneAt: null, checkedByUid: null, order: 0,
    updatedAt: 1, deletedAt: null, serverUpdatedAt: serverTimestamp(), schemaVersion: 'v24', ...extra,
  };
}

function invite(uid, extra = {}) {
  return {
    sharedWishId: 's1', inviterUid: uid, inviterName: '민준', title: '제주에서 한 달 살기', emoji: '🌴',
    category: 'category_want_to_go', date: 800_000_000, deadlineKind: 'date', stepCount: 2,
    expiresAt: Timestamp.fromMillis(Date.now() + 7 * DAY), usedAt: null, ...extra,
  };
}

async function seed(path, id, data) {
  await env.withSecurityRulesDisabled((context) => setDoc(doc(context.firestore(), path, id), data));
}

/// 민준(alice)과 지은(bob)이 함께하는 사본
async function seedPair() {
  const memberUids = ['alice', 'bob'];
  await seed('sharedWishes', 's1', sharedWish('alice', { memberUids, memberNames: { alice: '민준', bob: '지은' } }));
  await seed('sharedWishSteps', 'p1', step('alice', { memberUids }));
}

describe('TC-1 초대 만들기', () => {
  test('test_GH201_TC1_사본_단계10개_초대를_한배치로_만든다', async () => {
    const db = as('alice');
    const batch = writeBatch(db);
    batch.set(doc(db, 'sharedWishes', 's1'), sharedWish('alice'));
    for (let i = 0; i < 30; i += 1) batch.set(doc(db, 'sharedWishSteps', `p${i}`), step('alice', { order: i, checkedByUid: 'alice', isDone: 1 }));
    batch.set(doc(db, 'togetherInvites', TOKEN), invite('alice'));
    await assertSucceeds(batch.commit());
  });

  test('test_GH201_TC1_남을_멤버로_넣은_사본은_거부', async () => {
    const db = as('alice');
    await assertFails(setDoc(doc(db, 'sharedWishes', 's1'), sharedWish('alice', { memberUids: ['alice', 'bob'] })));
    await assertFails(setDoc(doc(db, 'sharedWishes', 's1'), sharedWish('bob')));
    await assertFails(setDoc(doc(db, 'sharedWishes', 's1'), sharedWish('alice', { memberNames: { alice: '민준', bob: '지은' } })));
  });

  test('test_GH201_TC1_길이와_필드를_벗어난_사본은_거부', async () => {
    const ref = doc(as('alice'), 'sharedWishes', 's1');
    await assertFails(setDoc(ref, sharedWish('alice', { title: '가'.repeat(41) })));
    await assertFails(setDoc(ref, sharedWish('alice', { title: '' })));
    await assertFails(setDoc(ref, sharedWish('alice', { memberNames: { alice: '가'.repeat(11) } })));
    await assertFails(setDoc(ref, sharedWish('alice', { category: 'category_want_to_get' })));
    // 메모·편지 같은 개인 기록은 필드 자체를 막는다
    await assertFails(setDoc(ref, sharedWish('alice', { memo: '비밀' })));
    await assertFails(setDoc(ref, sharedWish('alice', { futureLetter: '비밀' })));
  });
});

describe('TC-4 멤버는 같이 고친다', () => {
  beforeEach(seedPair);

  test('test_GH201_TC4_멤버는_읽고_제목과_단계를_고친다', async () => {
    const db = as('bob');
    await assertSucceeds(getDoc(doc(db, 'sharedWishes', 's1')));
    await assertSucceeds(getDocs(query(collection(db, 'sharedWishSteps'), where('memberUids', 'array-contains', 'bob'))));
    await assertSucceeds(updateDoc(doc(db, 'sharedWishes', 's1'), { title: '제주 두 달', updatedAt: 2, serverUpdatedAt: serverTimestamp() }));
    await assertSucceeds(updateDoc(doc(db, 'sharedWishSteps', 'p1'), {
      isDone: 1, doneAt: 2, checkedByUid: 'bob', updatedAt: 2, serverUpdatedAt: serverTimestamp(),
    }));
    await assertSucceeds(setDoc(doc(db, 'sharedWishSteps', 'p2'), step('bob', { memberUids: ['alice', 'bob'] })));
    await assertSucceeds(updateDoc(doc(db, 'sharedWishes', 's1'), { finishedByUid: 'bob', finishedAt: 3, updatedAt: 3, serverUpdatedAt: serverTimestamp() }));
  });

  test('test_GH201_TC4_상대가_체크한_단계의_제목을_고쳐도_체크한사람은_남는다', async () => {
    await seed('sharedWishSteps', 'p1', step('alice', { memberUids: ['alice', 'bob'], isDone: 1, checkedByUid: 'bob' }));
    await assertSucceeds(updateDoc(doc(as('alice'), 'sharedWishSteps', 'p1'), {
      title: '숙소 결제', checkedByUid: 'bob', updatedAt: 2, serverUpdatedAt: serverTimestamp(),
    }));
  });
});

describe('TC-12 멤버가 아니거나 경계를 넘으면 막는다', () => {
  beforeEach(seedPair);

  test('test_GH201_TC12_멤버가_아니면_읽기쓰기_거부', async () => {
    for (const db of [as('carol'), env.unauthenticatedContext().firestore()]) {
      await assertFails(getDoc(doc(db, 'sharedWishes', 's1')));
      await assertFails(getDoc(doc(db, 'sharedWishSteps', 'p1')));
      await assertFails(updateDoc(doc(db, 'sharedWishes', 's1'), { title: '바꿈', serverUpdatedAt: serverTimestamp() }));
      await assertFails(updateDoc(doc(db, 'sharedWishSteps', 'p1'), { title: '바꿈', serverUpdatedAt: serverTimestamp() }));
    }
    await assertFails(setDoc(doc(as('carol'), 'sharedWishSteps', 'p9'), step('carol', { memberUids: ['alice', 'bob'] })));
    await assertFails(setDoc(doc(as('carol'), 'sharedWishSteps', 'p9'), step('carol')));
  });

  test('test_GH201_TC12_멤버도_멤버정보와_카테고리는_못바꾼다', async () => {
    const ref = doc(as('bob'), 'sharedWishes', 's1');
    const stamp = { serverUpdatedAt: serverTimestamp() };
    await assertFails(updateDoc(ref, { memberUids: ['bob'], ...stamp }));
    await assertFails(updateDoc(ref, { memberUids: ['alice', 'bob', 'carol'], ...stamp }));
    await assertFails(updateDoc(ref, { memberNames: { alice: '바보', bob: '지은' }, ...stamp }));
    await assertFails(updateDoc(ref, { ownerUid: 'bob', ...stamp }));
    await assertFails(updateDoc(ref, { leftAt: 1, ...stamp }));
    await assertFails(updateDoc(ref, { category: 'category_want_to_do', ...stamp }));
    await assertFails(deleteDoc(ref));
  });

  test('test_GH201_TC12_부모와_다른_멤버로는_단계를_만들거나_고칠수없다', async () => {
    const db = as('alice');
    await assertFails(setDoc(doc(db, 'sharedWishSteps', 'p2'), step('alice')));
    await assertFails(setDoc(doc(db, 'sharedWishSteps', 'p2'), step('alice', { memberUids: ['alice', 'bob', 'carol'] })));
    await assertFails(updateDoc(doc(db, 'sharedWishSteps', 'p1'), { memberUids: ['alice'], serverUpdatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(db, 'sharedWishSteps', 'p1'), { sharedWishId: 's2', serverUpdatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(doc(db, 'sharedWishSteps', 'p1')));
  });

  test('test_GH201_TC12_남의이름으로_체크하거나_이룬것으로_적을수없다', async () => {
    const db = as('alice');
    await assertFails(updateDoc(doc(db, 'sharedWishSteps', 'p1'), { isDone: 1, checkedByUid: 'bob', serverUpdatedAt: serverTimestamp() }));
    await assertFails(setDoc(doc(db, 'sharedWishSteps', 'p2'), step('alice', { memberUids: ['alice', 'bob'], checkedByUid: 'bob' })));
    await assertFails(updateDoc(doc(db, 'sharedWishes', 's1'), { finishedByUid: 'bob', serverUpdatedAt: serverTimestamp() }));
  });

  test('test_GH201_TC12_단계제목은_40자까지', async () => {
    const ref = doc(as('alice'), 'sharedWishSteps', 'p1');
    await assertSucceeds(updateDoc(ref, { title: '가'.repeat(40), serverUpdatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { title: '가'.repeat(41), serverUpdatedAt: serverTimestamp() }));
  });

  test('test_GH201_TC12_같이해도_남의_wishes는_못본다', async () => {
    await seed('wishes', 'w1', { ownerUid: 'alice', memberUids: ['alice'], sharedWishId: 's1', memo: '비밀', updatedAt: 1, deletedAt: null });
    await assertFails(getDoc(doc(as('bob'), 'wishes', 'w1')));
    await assertFails(updateDoc(doc(as('bob'), 'wishes', 'w1'), { memo: '바꿈' }));
  });

  test('test_GH201_TC12_탈퇴한_계정은_쓸수없다', async () => {
    await seed('deletedUsers', 'bob', { deletedAt: 1 });
    await assertFails(updateDoc(doc(as('bob'), 'sharedWishes', 's1'), { title: '바꿈', serverUpdatedAt: serverTimestamp() }));
    await assertFails(updateDoc(doc(as('bob'), 'sharedWishSteps', 'p1'), { title: '바꿈', serverUpdatedAt: serverTimestamp() }));
  });
});

describe('TC-12 초대와 차단', () => {
  test('test_GH201_TC12_초대는_링크를_아는사람만_읽고_목록은_막는다', async () => {
    await seed('togetherInvites', TOKEN, invite('alice'));
    await assertSucceeds(getDoc(doc(env.unauthenticatedContext().firestore(), 'togetherInvites', TOKEN)));
    for (const uid of ['alice', 'bob']) {
      await assertFails(getDocs(collection(as(uid), 'togetherInvites')));
      await assertFails(getDocs(query(collection(as(uid), 'togetherInvites'), where('inviterUid', '==', uid))));
    }
  });

  test('test_GH201_TC12_초대는_혼자인_사본의_멤버만_만든다', async () => {
    await seed('sharedWishes', 's1', sharedWish('alice'));
    await assertSucceeds(setDoc(doc(as('alice'), 'togetherInvites', TOKEN), invite('alice')));
    await assertFails(setDoc(doc(as('bob'), 'togetherInvites', `B${TOKEN.slice(1)}`), invite('bob')));
    await seedPair();
    await assertFails(setDoc(doc(as('alice'), 'togetherInvites', `C${TOKEN.slice(1)}`), invite('alice')));
  });

  test('test_GH201_TC12_초대의_이름_기한_사용표시를_속일수없다', async () => {
    await seed('sharedWishes', 's1', sharedWish('alice'));
    const ref = doc(as('alice'), 'togetherInvites', TOKEN);
    await assertFails(setDoc(ref, invite('alice', { inviterName: '다른이름' })));
    await assertFails(setDoc(ref, invite('bob')));
    await assertFails(setDoc(ref, invite('alice', { expiresAt: Timestamp.fromMillis(Date.now() + 30 * DAY) })));
    await assertFails(setDoc(ref, invite('alice', { usedAt: serverTimestamp() })));
    await assertFails(setDoc(doc(as('alice'), 'togetherInvites', 'short'), invite('alice')));
  });

  test('test_GH201_TC12_초대는_고칠수없고_보낸사람만_지운다', async () => {
    await seed('togetherInvites', TOKEN, invite('alice', { usedAt: Timestamp.now() }));
    await assertFails(updateDoc(doc(as('alice'), 'togetherInvites', TOKEN), { usedAt: null }));
    await assertFails(deleteDoc(doc(as('bob'), 'togetherInvites', TOKEN)));
    await assertSucceeds(deleteDoc(doc(as('alice'), 'togetherInvites', TOKEN)));
  });

  test('test_GH201_TC12_차단은_만든사람만_다룬다', async () => {
    const block = { blockerUid: 'alice', blockedUid: 'bob', createdAt: serverTimestamp() };
    await assertSucceeds(setDoc(doc(as('alice'), 'togetherBlocks', 'alice_bob'), block));
    await assertSucceeds(getDoc(doc(as('alice'), 'togetherBlocks', 'alice_bob')));
    await assertFails(getDoc(doc(as('bob'), 'togetherBlocks', 'alice_bob')));
    await assertFails(deleteDoc(doc(as('bob'), 'togetherBlocks', 'alice_bob')));
    await assertFails(setDoc(doc(as('bob'), 'togetherBlocks', 'alice_carol'), { ...block, blockedUid: 'carol' }));
    await assertFails(setDoc(doc(as('alice'), 'togetherBlocks', 'alice_carol'), block));
  });
});

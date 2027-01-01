// GH-196 응원 링크 규칙 (TC-1·6·7). 사본은 주인 앱만 쓰고, 응원 수와 wishCheers 는 함수만 쓴다
import { after, before, beforeEach, describe, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where } from 'firebase/firestore';

const LINK = 'AbCdEfGhIjKlMnOpQrStUv';
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-seep-cheer',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const as = (uid) => env.authenticatedContext(uid).firestore();
const guest = () => env.unauthenticatedContext().firestore();

function copy(uid, extra = {}) {
  return {
    ownerUid: uid, wishId: 'w1', emoji: '🏔️', title: '한라산 백록담 올라가기', category: 'category_want_to_do',
    ddayDate: '2027-01-23', softDeadline: '', startedDate: '2026-12-01', finishedDate: null, timeZone: 'Asia/Seoul',
    stepsDone: 2, stepsTotal: 5, updatedAt: serverTimestamp(), ...extra,
  };
}

async function seed(path, id, data) {
  await env.withSecurityRulesDisabled((context) => setDoc(doc(context.firestore(), path, id), data));
}

const link = (db, id = LINK) => doc(db, 'cheerLinks', id);

describe('TC-1 사본 쓰기', () => {
  test('test_GH196_TC1_주인은_사본을_만들고_고친다', async () => {
    await assertSucceeds(setDoc(link(as('alice')), copy('alice'), { merge: true }));
    await assertSucceeds(setDoc(link(as('alice')), copy('alice', { stepsDone: 3 }), { merge: true }));
    await assertSucceeds(getDoc(link(as('alice'))));
  });

  test('test_GH196_TC1_응원이_온_사본도_고칠_수_있다', async () => {
    await seed('cheerLinks', LINK, copy('alice', { cheers: { cheer: 3 }, lastCheerAt: serverTimestamp() }));
    await assertSucceeds(setDoc(link(as('alice')), copy('alice', { finishedDate: '2027-01-20' }), { merge: true }));
  });

  test('test_GH196_TC1_메모_장소_사진_금액_편지는_사본에_쓸_수_없다', async () => {
    for (const field of ['memo', 'placeName', 'photoFileName', 'targetAmount', 'futureLetter', 'link']) {
      await assertFails(setDoc(link(as('alice')), copy('alice', { [field]: '비밀' })));
    }
  });
});

describe('TC-6 끄기', () => {
  test('test_GH196_TC6_주인이_끄면_다시_켤_수_없다', async () => {
    const db = as('alice');
    await setDoc(link(db), copy('alice'));
    await assertSucceeds(updateDoc(link(db), { revokedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    // 다시 보내도(재시도) 막히지 않는다
    await assertSucceeds(updateDoc(link(db), { revokedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
    // 예전 값을 들고 있던 다른 기기가 고쳐도 꺼진 채다
    await assertSucceeds(setDoc(link(db), copy('alice', { stepsDone: 4 }), { merge: true }));
    await assertFails(updateDoc(link(db), { revokedAt: null, updatedAt: serverTimestamp() }));
    await assertFails(setDoc(link(db), copy('alice')));
  });
});

describe('TC-7 남의 링크와 응원 수', () => {
  test('test_GH196_TC7_다른_사람은_사본을_읽거나_고칠_수_없다', async () => {
    await seed('cheerLinks', LINK, copy('alice'));
    await assertFails(getDoc(link(as('bob'))));
    await assertFails(getDoc(link(guest())));
    await assertFails(setDoc(link(as('bob')), copy('bob')));
    await assertFails(updateDoc(link(as('bob')), { title: '바꾸기', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(link(guest()), { revokedAt: serverTimestamp() }));
  });

  test('test_GH196_TC7_목록은_주인도_볼_수_없고_지울_수도_없다', async () => {
    await seed('cheerLinks', LINK, copy('alice'));
    await assertFails(getDocs(collection(as('bob'), 'cheerLinks')));
    await assertFails(getDocs(query(collection(as('alice'), 'cheerLinks'), where('ownerUid', '==', 'alice'))));
    await assertFails(deleteDoc(link(as('alice'))));
  });

  test('test_GH196_TC7_남의_이름이나_짧은_id로_만들_수_없다', async () => {
    await assertFails(setDoc(link(as('bob')), copy('alice')));
    await assertFails(setDoc(link(guest()), copy('alice')));
    await assertFails(setDoc(link(as('alice'), 'short'), copy('alice')));
  });

  test('test_GH196_TC7_응원_수는_주인도_쓸_수_없다', async () => {
    const db = as('alice');
    await assertFails(setDoc(link(db), copy('alice', { cheers: { cheer: 99 } })));
    await seed('cheerLinks', LINK, copy('alice', { cheers: { cheer: 1 } }));
    await assertFails(updateDoc(link(db), { 'cheers.cheer': 99, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(link(db), { lastCheerAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  });

  test('test_GH196_TC7_주인과_위시를_바꾸거나_값의_꼴이_틀리면_막는다', async () => {
    const db = as('alice');
    await setDoc(link(db), copy('alice'));
    const wrong = [{ ownerUid: 'bob' }, { wishId: 'w2' }, { title: '' }, { title: '가'.repeat(41) }, { category: 'other' }, { stepsDone: 6 }, { finishedDate: 1 }];
    for (const extra of wrong) {
      await assertFails(setDoc(link(db), copy('alice', extra), { merge: true }));
    }
  });

  test('test_GH196_TC7_wishCheers는_누구도_직접_읽거나_쓸_수_없다', async () => {
    await seed('cheerLinks', LINK, copy('alice'));
    await seed('wishCheers', `${LINK}_x`, { linkId: LINK, ownerUid: 'alice', kind: 'cheer' });
    for (const db of [as('alice'), as('bob'), guest()]) {
      await assertFails(getDoc(doc(db, 'wishCheers', `${LINK}_x`)));
      await assertFails(setDoc(doc(db, 'wishCheers', `${LINK}_y`), { linkId: LINK, ownerUid: 'alice', kind: 'cheer' }));
    }
  });

  test('test_GH196_TC7_탈퇴한_계정은_만들_수_없다', async () => {
    await seed('deletedUsers', 'alice', { deletedAt: serverTimestamp() });
    await assertFails(setDoc(link(as('alice')), copy('alice')));
  });
});

// GH-223 둘의 한마디 규칙 (TC-15·16). 표시는 멤버 둘이, 글은 자기 글을 남긴 사람만 읽는다
import { after, before, beforeEach, describe, test } from 'node:test';
import { readFileSync } from 'node:fs';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, deleteField, doc, getDoc, getDocs, orderBy, query, serverTimestamp, setDoc, Timestamp, updateDoc, where, writeBatch,
} from 'firebase/firestore';

const MEMBERS = ['alice', 'bob'];
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-seep-together-note',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();

function marker(uid, extra = {}) {
  return {
    sharedWishId: 's1', authorUid: uid, memberUids: MEMBERS, updatedAt: 1, deletedAt: null,
    serverUpdatedAt: serverTimestamp(), schemaVersion: 'v25', ...extra,
  };
}

const text = (uid, extra = {}) => ({ sharedWishId: 's1', authorUid: uid, text: '정말 좋았어요', ...extra });

async function seed(path, id, data) {
  await env.withSecurityRulesDisabled((context) => setDoc(doc(context.firestore(), path, id), data));
}

async function seedCopy(memberUids = MEMBERS) {
  await seed('sharedWishes', 's1', { ownerUid: 'alice', memberUids, title: '제주', updatedAt: 1, deletedAt: null });
}

async function seedNote(uid) {
  await seed('sharedWishNotes', `s1_${uid}`, marker(uid));
  await seed('sharedWishNoteTexts', `s1_${uid}`, text(uid));
}

/// 앱과 같이 표시와 글을 한 배치로 쓴다
function leave(uid, { id = `s1_${uid}`, markerExtra = {}, textExtra = {} } = {}) {
  const db = as(uid);
  const batch = writeBatch(db);
  batch.set(doc(db, 'sharedWishNotes', id), { ...marker(uid, markerExtra), purgeAt: deleteField() }, { merge: true });
  batch.set(doc(db, 'sharedWishNoteTexts', id), text(uid, textExtra));
  return batch.commit();
}

function withdraw(uid) {
  const db = as(uid);
  const batch = writeBatch(db);
  batch.set(doc(db, 'sharedWishNotes', `s1_${uid}`), { ...marker(uid, { updatedAt: 2, deletedAt: 2 }), purgeAt: Timestamp.now() }, { merge: true });
  batch.delete(doc(db, 'sharedWishNoteTexts', `s1_${uid}`));
  return batch.commit();
}

beforeEach(async () => {
  await env.clearFirestore();
  await seedCopy();
});

describe('TC-15 글은 자기 글을 남긴 멤버에게만 열린다', () => {
  test('test_GH223_TC15_내글이없으면_표시만_읽히고_글은_막힌다', async () => {
    await seedNote('bob');
    await assertSucceeds(getDoc(doc(as('alice'), 'sharedWishNotes', 's1_bob')));
    await assertSucceeds(getDocs(query(
      collection(as('alice'), 'sharedWishNotes'), where('memberUids', 'array-contains', 'alice'), orderBy('serverUpdatedAt'),
    )));
    await assertFails(getDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_bob')));
  });

  test('test_GH223_TC15_내글을_남기면_읽히고_거두면_다시_막힌다', async () => {
    await seedNote('bob');
    await assertSucceeds(leave('alice'));
    await assertSucceeds(getDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_bob')));
    await assertSucceeds(withdraw('alice'));
    await assertFails(getDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_bob')));
    // 거둔 뒤 다시 남길 수 있다
    await assertSucceeds(leave('alice', { markerExtra: { updatedAt: 3 }, textExtra: { text: '다시 남겨요' } }));
    await assertSucceeds(getDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_bob')));
  });

  test('test_GH223_TC15_내글은_상대가_안남겨도_읽히고_없어도_물어볼수있다', async () => {
    await assertSucceeds(getDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_alice')));
    await assertSucceeds(leave('alice'));
    await assertSucceeds(getDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_alice')));
    // 거둔 적 없는데 거두기만 올라와도 된다(오프라인에서 남기고 바로 거둠)
    await assertSucceeds(withdraw('bob'));
  });
});

describe('TC-16 경계를 넘으면 막는다', () => {
  test('test_GH223_TC16_멤버가_아니면_읽기쓰기_거부', async () => {
    await seedNote('alice');
    await seedNote('bob');
    await seedNote('carol');
    for (const db of [as('carol'), env.unauthenticatedContext().firestore()]) {
      await assertFails(getDoc(doc(db, 'sharedWishNotes', 's1_bob')));
      await assertFails(getDoc(doc(db, 'sharedWishNoteTexts', 's1_bob')));
      await assertFails(deleteDoc(doc(db, 'sharedWishNoteTexts', 's1_bob')));
    }
    await env.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), 'sharedWishNoteTexts', 's1_carol')));
    await assertFails(leave('carol'));
    await assertFails(leave('carol', { markerExtra: { memberUids: ['alice', 'carol'] } }));
  });

  test('test_GH223_TC16_글목록은_아무도_못본다', async () => {
    await seedNote('alice');
    await seedNote('bob');
    await assertFails(getDocs(collection(as('alice'), 'sharedWishNoteTexts')));
    await assertFails(getDocs(query(collection(as('alice'), 'sharedWishNoteTexts'), where('authorUid', '==', 'alice'))));
  });

  test('test_GH223_TC16_남의이름으로_쓰거나_지울수없다', async () => {
    await assertFails(leave('alice', { id: 's1_bob' }));
    await assertFails(leave('alice', { markerExtra: { authorUid: 'bob' }, textExtra: { authorUid: 'bob' } }));
    await assertFails(leave('alice', { id: 's2_alice' }));
    await seedNote('bob');
    await assertFails(deleteDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_bob')));
    await assertFails(updateDoc(doc(as('alice'), 'sharedWishNotes', 's1_bob'), { deletedAt: 2, serverUpdatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(doc(as('bob'), 'sharedWishNotes', 's1_bob')));
  });

  test('test_GH223_TC16_남긴글은_고칠수없다', async () => {
    await seedNote('alice');
    await assertFails(updateDoc(doc(as('alice'), 'sharedWishNoteTexts', 's1_alice'), { text: '바꿈' }));
    await assertFails(leave('alice', { textExtra: { text: '바꿈' } }));
  });

  test('test_GH223_TC16_혼자인_사본에는_남길수없다', async () => {
    await seedCopy(['alice']);
    await assertFails(leave('alice'));
    await assertFails(leave('alice', { markerExtra: { memberUids: ['alice'] } }));
  });

  test('test_GH223_TC16_표시와글은_따로_만들수없고_표시에_글을_넣을수없다', async () => {
    const db = as('alice');
    await assertFails(setDoc(doc(db, 'sharedWishNotes', 's1_alice'), marker('alice')));
    await assertFails(setDoc(doc(db, 'sharedWishNoteTexts', 's1_alice'), text('alice')));
    await assertFails(leave('alice', { markerExtra: { text: '새어 나감' } }));
    await assertFails(leave('alice', { textExtra: { feeling: 'better' } }));
  });

  test('test_GH223_TC16_글은_비어있거나_너무길수없고_탈퇴한계정은_못쓴다', async () => {
    await assertFails(leave('alice', { textExtra: { text: '' } }));
    await assertFails(leave('alice', { textExtra: { text: '가'.repeat(401) } }));
    await seed('deletedUsers', 'alice', { deletedAt: 1 });
    await assertFails(leave('alice'));
  });
});

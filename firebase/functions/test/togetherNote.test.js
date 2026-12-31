// GH-223 둘의 한마디: 그만 같이 하기·탈퇴 때 두 사람의 표시와 글을 지운다 (TC-13·14)
import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';

import { Timestamp } from 'firebase-admin/firestore';

import { eraseUserData } from '../eraseUserData.js';
import { joinTogether, leaveTogether } from '../together.js';
import { bucket, clearAll, db, seed, syncedDoc } from './helpers.js';

const TOKEN = 'AbCdEfGhIjKlMnOpQrStUv';

async function seedTogether(id) {
  const memberUids = ['alice', 'bob'];
  await seed('sharedWishes', id, {
    ownerUid: 'alice', memberUids, memberNames: { alice: '민준', bob: '지은' }, title: '제주', emoji: '🌴',
    category: 'category_want_to_go', date: null, deadlineKind: '', updatedAt: 1, deletedAt: null, serverUpdatedAt: Timestamp.fromMillis(1),
  });
  for (const uid of memberUids) {
    await seed('sharedWishNotes', `${id}_${uid}`, { sharedWishId: id, authorUid: uid, memberUids, updatedAt: 1, deletedAt: null });
    await seed('sharedWishNoteTexts', `${id}_${uid}`, { sharedWishId: id, authorUid: uid, text: `${uid}의 한마디` });
  }
}

const ids = async (name) => (await db.collection(name).get()).docs.map((doc) => doc.id).sort();

beforeEach(async () => {
  await clearAll();
  await seedTogether('s1');
  await seedTogether('s2');
  await seed('wishes', 'w-alice', syncedDoc('alice', ['alice'], { finishNote: 'alice의 한마디', sharedWishId: 's1' }));
  await seed('wishes', 'w-bob', syncedDoc('bob', ['bob'], { finishNote: 'bob의 한마디', sharedWishId: 's1' }));
});

describe('TC-13 그만 같이 하기', () => {
  test('test_GH223_TC13_한사람이_나가면_두사람의_표시와글이_지워지고_소감원본은_남는다', async () => {
    await leaveTogether({ db, uid: 'alice', sharedWishId: 's1' });

    assert.deepEqual(await ids('sharedWishNotes'), ['s2_alice', 's2_bob']);
    assert.deepEqual(await ids('sharedWishNoteTexts'), ['s2_alice', 's2_bob']);
    for (const uid of ['alice', 'bob']) {
      assert.equal((await db.collection('wishes').doc(`w-${uid}`).get()).get('finishNote'), `${uid}의 한마디`);
    }
  });

  test('test_GH223_TC13_새로_초대받은_사람에게는_예전글이_없다', async () => {
    await leaveTogether({ db, uid: 'alice', sharedWishId: 's1' });
    await seed('togetherInvites', TOKEN, {
      sharedWishId: 's1', inviterUid: 'bob', inviterName: '지은', title: '제주', emoji: '🌴', category: 'category_want_to_go', date: null,
      deadlineKind: '', stepCount: 0, expiresAt: Timestamp.fromMillis(Date.now() + 1000 * 60), usedAt: null,
    });

    await joinTogether({ db, uid: 'carol', token: TOKEN, name: '서연' });

    const visible = await db.collection('sharedWishNotes').where('memberUids', 'array-contains', 'carol').get();
    assert.equal(visible.size, 0);
    assert.equal((await ids('sharedWishNoteTexts')).some((id) => id.startsWith('s1_')), false);
  });

  test('test_GH223_TC13_멤버가_아닌사람이_부르면_지우지않는다', async () => {
    await leaveTogether({ db, uid: 'carol', sharedWishId: 's1' });
    assert.equal((await ids('sharedWishNoteTexts')).length, 4);
  });
});

describe('TC-14 탈퇴', () => {
  test('test_GH223_TC14_탈퇴하면_같이하던_모든싶의_표시와글이_지워지고_상대_소감은_남는다', async () => {
    await eraseUserData({ db, bucket, uid: 'alice' });

    assert.deepEqual(await ids('sharedWishNotes'), []);
    assert.deepEqual(await ids('sharedWishNoteTexts'), []);
    assert.equal((await db.collection('wishes').doc('w-bob').get()).get('finishNote'), 'bob의 한마디');
  });
});

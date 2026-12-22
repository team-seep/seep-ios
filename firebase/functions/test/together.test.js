// GH-201 같이 이루기: 수락·나가기·탈퇴·초대 페이지 (TC-4·6·10·11·12·15·24)
import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';

import { Timestamp } from 'firebase-admin/firestore';

import { eraseUserData } from '../eraseUserData.js';
import { loadInvite, pageLanguage, renderInvitePage } from '../invitePage.js';
import { joinTogether, leaveTogether } from '../together.js';
import { bucket, clearAll, db, seed } from './helpers.js';

const TOKEN = 'AbCdEfGhIjKlMnOpQrStUv';
const DAY = 24 * 60 * 60 * 1000;

beforeEach(clearAll);

async function seedCopy({ members = { alice: '민준' }, id = 's1' } = {}) {
  const memberUids = Object.keys(members);
  await seed('sharedWishes', id, {
    ownerUid: memberUids[0], memberUids, memberNames: members, title: '제주에서 한 달 살기', emoji: '🌴',
    category: 'category_want_to_go', date: 800_000_000, deadlineKind: 'date', finishedByUid: null, finishedAt: null,
    updatedAt: 1.5, deletedAt: null, serverUpdatedAt: Timestamp.fromMillis(1), schemaVersion: 'v24',
  });
  for (const [index, checkedByUid] of [null, memberUids[0]].entries()) {
    await seed('sharedWishSteps', `${id}-p${index}`, {
      sharedWishId: id, memberUids, title: `단계 ${index}`, isDone: checkedByUid ? 1 : 0, doneAt: null, checkedByUid, order: index,
      updatedAt: 1, deletedAt: null, serverUpdatedAt: Timestamp.fromMillis(1), schemaVersion: 'v24',
    });
  }
}

async function seedInvite(extra = {}, token = TOKEN) {
  await seed('togetherInvites', token, {
    sharedWishId: 's1', inviterUid: 'alice', inviterName: '민준', title: '제주에서 한 달 살기', emoji: '🌴',
    category: 'category_want_to_go', date: 800_000_000, deadlineKind: 'date', stepCount: 2,
    expiresAt: Timestamp.fromMillis(Date.now() + 7 * DAY), usedAt: null, ...extra,
  });
}

const copy = async (id = 's1') => (await db.collection('sharedWishes').doc(id).get());
const steps = async (id = 's1') => (await db.collection('sharedWishSteps').where('sharedWishId', '==', id).get()).docs;
const join = (uid = 'bob', name = '지은') => joinTogether({ db, uid, token: TOKEN, name });
const rejects = (promise, reason) => assert.rejects(promise, (error) => error.reason === reason);

describe('TC-4 수락하면 둘이 함께한다', () => {
  test('test_GH201_TC4_수락하면_사본과_단계에_멤버가_되고_내용을_돌려받는다', async () => {
    await seedCopy();
    await seedInvite();

    const joined = await join('bob', ' 지은 ');

    const shared = await copy();
    assert.deepEqual(shared.get('memberUids'), ['alice', 'bob']);
    assert.deepEqual(shared.get('memberNames'), { alice: '민준', bob: '지은' });
    assert.ok(shared.get('serverUpdatedAt').toMillis() > 1, '받아오기 커서가 움직여야 상대도 받는다');
    for (const step of await steps()) {
      assert.deepEqual(step.get('memberUids'), ['alice', 'bob']);
      assert.ok(step.get('serverUpdatedAt').toMillis() > 1);
    }
    assert.ok((await db.collection('togetherInvites').doc(TOKEN).get()).get('usedAt'));
    assert.equal(joined.sharedWish.id, 's1');
    assert.equal(joined.sharedWish.title, '제주에서 한 달 살기');
    assert.deepEqual(joined.sharedWish.memberUids, ['alice', 'bob']);
    assert.equal(joined.steps.length, 2);
    assert.equal('ownerUid' in joined.sharedWish, false);
  });

  test('test_GH201_TC4_응답을_못받고_다시눌러도_같은결과', async () => {
    await seedCopy();
    await seedInvite();
    await join();
    const again = await join();
    assert.equal(again.sharedWish.id, 's1');
    assert.deepEqual((await copy()).get('memberUids'), ['alice', 'bob']);
  });
});

describe('TC-11·12 수락을 거부하는 경우', () => {
  test('test_GH201_TC11_이미_둘이면_full', async () => {
    await seedCopy({ members: { alice: '민준', bob: '지은' } });
    await seedInvite();
    await rejects(join('carol', '서연'), 'full');
    assert.equal((await copy()).get('memberUids').length, 2);
  });

  test('test_GH201_TC11_동시에_수락해도_한사람만_들어온다', async () => {
    await seedCopy();
    await seedInvite();
    const results = await Promise.allSettled([join('bob', '지은'), join('carol', '서연')]);
    assert.equal(results.filter((item) => item.status === 'fulfilled').length, 1);
    assert.equal((await copy()).get('memberUids').length, 2);
  });

  test('test_GH201_TC12_만료_사용됨_자기초대_없는초대를_각각_거부', async () => {
    await rejects(join(), 'not-found');
    await seedCopy();
    await seedInvite({ expiresAt: Timestamp.fromMillis(Date.now() - 1000) });
    await rejects(join(), 'expired');
    await seedInvite({ usedAt: Timestamp.now() });
    await rejects(join(), 'used');
    await seedInvite();
    await rejects(join('alice', '민준'), 'own-invite');
    await rejects(join('bob', ''), 'invalid-name');
    await rejects(join('bob', '가'.repeat(11)), 'invalid-name');
    await rejects(joinTogether({ db, uid: 'bob', token: '../wishes/x', name: '지은' }), 'not-found');
  });

  test('test_GH201_TC10_어느쪽이_차단했어도_거부', async () => {
    await seedCopy();
    await seedInvite();
    for (const id of ['alice_bob', 'bob_alice']) {
      const [blockerUid, blockedUid] = id.split('_');
      await seed('togetherBlocks', id, { blockerUid, blockedUid });
      await rejects(join(), 'blocked');
      await db.collection('togetherBlocks').doc(id).delete();
    }
    await join();
  });
});

describe('TC-10·24 나가기와 초대 취소', () => {
  test('test_GH201_TC10_나가면_상대만_남고_단계는_그대로', async () => {
    await seedCopy({ members: { alice: '민준', bob: '지은' } });

    const result = await leaveTogether({ db, uid: 'alice', sharedWishId: 's1' });

    const shared = await copy();
    assert.deepEqual(result, { left: true, deleted: false });
    assert.deepEqual(shared.get('memberUids'), ['bob']);
    assert.deepEqual(shared.get('memberNames'), { bob: '지은' });
    // 만든 사람이 나가면 남은 사람이 주인이 된다. 안 그러면 탈퇴 정리가 남의 사본을 지운다
    assert.equal(shared.get('ownerUid'), 'bob');
    assert.ok(shared.get('leftAt') > 0);
    assert.equal((await steps()).length, 2);
    for (const step of await steps()) assert.deepEqual(step.get('memberUids'), ['bob']);
  });

  test('test_GH201_TC10_멤버가_아닌사람은_남을_내보낼수없다', async () => {
    await seedCopy();
    assert.deepEqual(await leaveTogether({ db, uid: 'carol', sharedWishId: 's1' }), { left: false, deleted: false });
    assert.deepEqual((await copy()).get('memberUids'), ['alice']);
    assert.deepEqual(await leaveTogether({ db, uid: 'carol', sharedWishId: 'a/b' }), { left: false, deleted: false });
  });

  test('test_GH201_TC24_혼자일때_나가면_사본_단계_초대가_지워져_링크를_못쓴다', async () => {
    await seedCopy();
    await seedInvite();
    assert.deepEqual(await leaveTogether({ db, uid: 'alice', sharedWishId: 's1' }), { left: true, deleted: true });
    assert.equal((await copy()).exists, false);
    assert.equal((await steps()).length, 0);
    await rejects(join(), 'not-found');
  });
});

describe('나가기와 수락이 겹칠 때', () => {
  test('test_GH201_TC24_취소하는사이_상대가_들어왔으면_나가지않고_거부한다', async () => {
    await seedCopy();
    await seedInvite();
    await join();
    await rejects(leaveTogether({ db, uid: 'alice', sharedWishId: 's1', onlyIfAlone: true }), 'full');
    assert.deepEqual((await copy()).get('memberUids'), ['alice', 'bob']);
  });

  test('test_GH201_TC10_이룬사람이_나가면_이룬표시도_지운다', async () => {
    await seedCopy({ members: { alice: '민준', bob: '지은' } });
    await db.collection('sharedWishes').doc('s1').update({ finishedByUid: 'bob', finishedAt: 5 });
    await leaveTogether({ db, uid: 'bob', sharedWishId: 's1' });
    assert.equal((await copy()).get('finishedByUid'), null);
    assert.equal((await copy()).get('finishedAt'), null);
  });
});

describe('TC-15 탈퇴', () => {
  test('test_GH201_TC15_전에_나온사본의_체크표시에서도_uid를_지운다', async () => {
    await seedCopy({ members: { alice: '민준', bob: '지은' } });
    await leaveTogether({ db, uid: 'alice', sharedWishId: 's1' });
    await eraseUserData({ db, bucket, uid: 'alice' });
    assert.equal(JSON.stringify((await steps()).map((step) => step.data())).includes('alice'), false);
  });

  test('test_GH201_TC15_탈퇴하면_내uid와_이름이_빠지고_상대사본은_남는다', async () => {
    await seedCopy({ members: { alice: '민준', bob: '지은' } });
    await db.collection('sharedWishes').doc('s1').update({ finishedByUid: 'alice', finishedAt: 5 });
    await seedCopy({ id: 'solo' });
    await seedInvite({ sharedWishId: 'solo' });
    await seed('togetherBlocks', 'alice_carol', { blockerUid: 'alice', blockedUid: 'carol' });
    await seed('togetherBlocks', 'dave_alice', { blockerUid: 'dave', blockedUid: 'alice' });

    await eraseUserData({ db, bucket, uid: 'alice' });

    const shared = await copy();
    assert.equal(shared.exists, true);
    assert.equal((await steps()).length, 2);
    assert.equal((await copy('solo')).exists, false);
    assert.equal((await steps('solo')).length, 0);
    for (const name of ['togetherInvites', 'togetherBlocks']) {
      assert.equal((await db.collection(name).get()).size, 0, `${name}가 남았다`);
    }
    const left = JSON.stringify([shared.data(), ...(await steps()).map((step) => step.data())]);
    assert.equal(left.includes('alice'), false);
    assert.equal(left.includes('민준'), false);
    assert.deepEqual(shared.get('memberUids'), ['bob']);
    // 두 번 불려도 결과가 같다
    assert.deepEqual(await eraseUserData({ db, bucket, uid: 'alice' }), { deleted: 0, detached: 0 });
  });
});

describe('TC-6 앱이 없는 사람의 초대 페이지', () => {
  test('test_GH201_TC6_쓸수있는초대면_이름_제목_AppStore가_보인다', async () => {
    await seedCopy();
    await seedInvite();
    const html = renderInvitePage({ invite: await loadInvite({ db, token: TOKEN }), token: TOKEN });
    for (const text of ['민준님이 같이 이루자고 해요', '제주에서 한 달 살기', '🌴', 'https://apps.apple.com/app/id1559479928', '이 링크를 다시 눌러']) {
      assert.ok(html.includes(text), `${text}가 없다`);
    }
  });

  test('test_GH201_TC6_만료_사용됨_정원초과_없는초대면_못쓴다고_보인다', async () => {
    await seedCopy();
    await seedInvite({ expiresAt: Timestamp.fromMillis(Date.now() - 1000) });
    assert.equal(await loadInvite({ db, token: TOKEN }), null);
    await seedInvite({ usedAt: Timestamp.now() });
    assert.equal(await loadInvite({ db, token: TOKEN }), null);
    await seedInvite();
    await seedCopy({ members: { alice: '민준', bob: '지은' } });
    assert.equal(await loadInvite({ db, token: TOKEN }), null);
    assert.equal(await loadInvite({ db, token: 'nope' }), null);
    const html = renderInvitePage({ invite: null, token: 'nope' });
    assert.ok(html.includes('더 이상 쓸 수 없는 초대예요'));
    assert.equal(html.includes('민준'), false);
  });

  test('test_GH201_TC6_상대가_쓴글자는_HTML로_실행되지않는다', () => {
    const invite = { inviterName: '<b>x', title: '"><script>alert(1)</script>', emoji: "'" };
    const html = renderInvitePage({ invite, token: TOKEN });
    assert.equal(html.includes('<script>'), false);
    assert.equal(html.includes('<b>x'), false);
    assert.equal(pageLanguage('en-US,en;q=0.9'), 'en');
    assert.equal(pageLanguage('ko-KR'), 'ko');
  });
});

// GH-196 응원 링크: 응원 쓰기·페이지·탈퇴 (TC-3·5·6·7·8)
import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';

import { makeSenderId, loadCheerLink, senderId, sendCheer } from '../cheer.js';
import { renderCheerPage } from '../cheerPage.js';
import { eraseUserData } from '../eraseUserData.js';
import { bucket, clearAll, db, PROJECT_ID, seed } from './helpers.js';

const LINK = 'AbCdEfGhIjKlMnOpQrStUv';
const NOW = new Date('2026-12-12T03:00:00Z');
const friend = makeSenderId();

beforeEach(clearAll);

const copy = (extra = {}) => ({
  ownerUid: 'alice', wishId: 'w1', emoji: '🏔️', title: '한라산 백록담 올라가기', category: 'category_want_to_do',
  ddayDate: '2027-01-23', softDeadline: '', startedDate: '2026-12-01', finishedDate: null, timeZone: 'Asia/Seoul',
  stepsDone: 2, stepsTotal: 5, updatedAt: new Date(), ...extra,
});
const send = (kind, sender = friend, linkId = LINK) => sendCheer({ db, linkId, sender, kind });
const cheers = async () => (await db.collection('wishCheers').get()).docs;
const counts = async () => (await db.collection('cheerLinks').doc(LINK).get()).get('cheers');
const render = (link, extra = {}) => renderCheerPage({ page: { link, myKind: null }, linkId: LINK, now: NOW, ...extra });

describe('TC-3 응원 누르기', () => {
  test('test_GH196_TC3_한_사람은_하나이고_다시_누르면_종류만_바뀐다', async () => {
    await seed('cheerLinks', LINK, copy());

    assert.equal(await send('cheer'), true);
    assert.equal(await send('cheer'), true);
    assert.deepEqual(await counts(), { cheer: 1 });

    assert.equal(await send('cando'), true);
    assert.deepEqual(await counts(), { cheer: 0, cando: 1 });
    const [doc, ...others] = await cheers();
    assert.equal(others.length, 0);
    assert.equal(doc.id, `${LINK}_${friend}`);
    assert.equal(doc.get('kind'), 'cando');
    assert.equal(doc.get('ownerUid'), 'alice');
  });

  test('test_GH196_TC3_동시에_눌러도_합계가_맞는다', async () => {
    await seed('cheerLinks', LINK, copy());

    await Promise.all(Array.from({ length: 5 }, () => send('cheer', makeSenderId())));

    assert.deepEqual(await counts(), { cheer: 5 });
    assert.equal((await cheers()).length, 5);
  });

  test('test_GH196_TC3_페이지에서_누르면_쿠키로_나를_기억하고_누른_버튼이_켜진다', async () => {
    await seed('cheerLinks', LINK, copy());
    const url = `http://127.0.0.1:5001/${PROJECT_ID}/us-central1/cheerPage/c/${LINK}`;
    const post = (kind, cookie) => fetch(url, {
      method: 'POST', redirect: 'manual', body: new URLSearchParams({ kind }), headers: cookie ? { cookie } : {},
    });

    const first = await post('cheer');
    assert.equal(first.status, 303);
    assert.equal(first.headers.get('location'), `/c/${LINK}`);
    const cookie = first.headers.get('set-cookie').split(';')[0];
    await post('cando', cookie);

    assert.deepEqual(await counts(), { cheer: 0, cando: 1 });
    const html = await (await fetch(url, { headers: { cookie, 'accept-language': 'ko' } })).text();
    assert.match(html, /value="cando" aria-pressed="true"/);
    assert.match(html, /value="cheer" aria-pressed="false"/);
    assert.match(html, /응원을 보냈어요!/);
  });

  test('test_GH196_TC3_우리가_만든_꼴이_아닌_쿠키는_쓰지_않는다', () => {
    assert.equal(senderId(`a=1; __session=${friend}`), friend);
    for (const cookie of [undefined, '', '__session=', '__session=../../x', `other=${friend}`]) assert.equal(senderId(cookie), null);
  });
});

describe('TC-5 페이지가 싶을 따라간다', () => {
  test('test_GH196_TC5_이루기_전에는_D-day_하는중_단계와_버튼_둘', () => {
    const html = render(copy({ stepsDone: 3 }));
    assert.match(html, /친구가 하고 싶은 것/);
    assert.match(html, /class="badge later">D-42</);
    assert.match(html, /하고 있어요 · 12일째/);
    assert.match(html, /3\/5/);
    assert.match(html, /힘내요/);
    assert.match(html, /할 수 있어요/);
    assert.doesNotMatch(html, /축하해요/);
  });

  test('test_GH196_TC5_이루면_축하해요만_보이고_전에_누른_응원은_보냈다고_하지_않는다', () => {
    const html = renderCheerPage({ page: { link: copy({ finishedDate: '2026-12-10' }), myKind: 'cheer' }, linkId: LINK, now: NOW });
    assert.match(html, /이뤘어요! · 2026년 12월 10일/);
    assert.match(html, /축하해요/);
    assert.doesNotMatch(html, /힘내요|할 수 있어요|D-42|응원을 보냈어요/);
  });

  test('test_GH196_TC5_뱃지는_주인_시간대와_앱의_규칙을_따른다', () => {
    const cases = [
      [{ ddayDate: '2026-12-12' }, 'urgent">D-Day'],
      [{ ddayDate: '2026-12-12', timeZone: 'Pacific/Kiritimati' }, 'urgent">D-Day'],
      [{ ddayDate: '2026-12-12', timeZone: 'America/Los_Angeles' }, 'urgent">D-1'],
      [{ ddayDate: '2026-12-10' }, 'past">D+2'],
      [{ ddayDate: '2026-12-31' }, 'soon">D-19'],
      [{ ddayDate: '2029-01-01' }, 'later">먼훗날'],
      [{ ddayDate: '2026-12-31', softDeadline: 'month' }, 'soon">이번 달 안'],
      [{ ddayDate: '2026-12-31', softDeadline: 'year' }, 'soon">올해 안'],
      [{ ddayDate: '2027-12-31', softDeadline: 'next_year' }, 'later">내년까지'],
      [{ ddayDate: '2026-12-12', timeZone: 'Nowhere/Bad' }, 'urgent">D-Day'],
    ];
    for (const [extra, expected] of cases) assert.ok(render(copy(extra)).includes(`badge ${expected}<`), expected);
    assert.doesNotMatch(render(copy({ ddayDate: null, startedDate: null, stepsTotal: 0, stepsDone: 0 })), /class="(badge|status|steps)/);
  });

  test('test_GH196_TC5_제목은_이스케이프하고_미리보기에는_넣지_않는다', () => {
    const html = render(copy({ title: '<script>alert(1)</script>', emoji: '"' }));
    assert.doesNotMatch(html, /<script>/);
    assert.match(html, /og:title" content="친구가 응원을 기다려요"/);
    assert.doesNotMatch(html.split('</head>')[0], /alert/);
    assert.match(render(copy(), { language: 'en' }), /Keep going/);
  });
});

describe('TC-6·7 끊긴 링크와 누를 수 없는 응원', () => {
  test('test_GH196_TC6_끊긴_링크는_볼_수_없고_응원도_막힌다', async () => {
    await seed('cheerLinks', LINK, copy({ revokedAt: new Date() }));

    assert.equal(await loadCheerLink({ db, linkId: LINK, sender: friend }), null);
    assert.equal(await send('cheer'), false);
    assert.equal((await cheers()).length, 0);
    const html = renderCheerPage({ page: null, linkId: LINK });
    assert.match(html, /더 이상 볼 수 없는 싶이에요/);
    assert.match(html, /App Store에서 싶 받기/);
    assert.doesNotMatch(html, /<form/);
  });

  test('test_GH196_TC7_없는_링크_틀린_종류_이루기_전_축하는_쓰지_않는다', async () => {
    assert.equal(await send('cheer'), false);
    await seed('cheerLinks', LINK, copy());
    for (const kind of ['congrats', 'other', undefined, '__proto__']) assert.equal(await send(kind), false);
    assert.equal(await send('cheer', 'bad/id'), false);
    assert.equal(await send('cheer', friend, '../wishes/w1'), false);

    await seed('cheerLinks', LINK, copy({ finishedDate: '2026-12-10' }));
    assert.equal(await send('cheer'), false);
    assert.equal((await cheers()).length, 0);
    assert.equal(await send('congrats'), true);
  });
});

describe('TC-8 탈퇴', () => {
  test('test_GH196_TC8_내_링크와_거기_온_응원만_지운다', async () => {
    const other = 'ZbCdEfGhIjKlMnOpQrStUv';
    await seed('cheerLinks', LINK, copy());
    await seed('cheerLinks', other, copy({ ownerUid: 'bob' }));
    await send('cheer');
    await send('cheer', friend, other);

    await eraseUserData({ db, bucket, uid: 'alice' });

    assert.deepEqual((await db.collection('cheerLinks').get()).docs.map((doc) => doc.id), [other]);
    assert.deepEqual((await cheers()).map((doc) => doc.id), [`${other}_${friend}`]);
  });
});

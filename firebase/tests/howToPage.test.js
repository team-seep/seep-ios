// "어떻게 이뤘어요?" 읽기 페이지 (GH-221). 에뮬레이터가 필요 없다: node --test howToPage.test.js
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { CURRENCIES, LIMITS, decodeHowTo } from '../hosting/how-to/codec.js';
import { COPY, durationText, money, pageLanguage } from '../hosting/how-to/copy.js';
import { appLink, render } from '../hosting/how-to/page.js';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
// 앱(HowToLinkTests.swift)과 같은 테스트 값
const vectors = JSON.parse(read('../../seep-iosTests/Features/HowTo/howToVectors.json'));

/** 글자를 넣는 길이 textContent·append 뿐인 작은 DOM */
const fakeDocument = {
  createElement: (tag) => ({
    tag,
    children: [],
    attributes: {},
    append(...nodes) { this.children.push(...nodes); },
    setAttribute(name, value) { this.attributes[name] = value; },
  }),
};
const location = (code) => ({ hash: `#${code}`, hostname: 'seep-ios.web.app', href: `https://seep-ios.web.app/r#${code}` });
const flatten = (nodes) => nodes.flatMap((node) => [node, ...flatten(node.children)]);
const texts = (nodes) => flatten(nodes).map((node) => node.textContent).filter((text) => text != null);

async function page(vector, language = 'ko') {
  return render(fakeDocument, await decodeHowTo(vector.code), { language, location: location(vector.code) });
}

test('TC-8: 링크를 풀면 보낸 내용과 순서가 같다', async () => {
  for (const { name, code, plan } of vectors.valid) {
    assert.deepEqual(await decodeHowTo(`#${code}`), plan, name);
  }
});

test('TC-8: 고른 내용이 순서대로 보이고, 빠진 것은 제목도 없다', async () => {
  const all = texts(await page(vectors.valid[0]));
  const order = ['친구가 이룬 방법이에요', '🌅', '성산일출봉 해돋이 보기', '5개월 걸렸어요', '가고 싶은 곳', '순서', '3',
    '1', '전날 근처에 숙소 잡기', '2', '해 뜨는 시간 찾아보기', '3', '한 시간 전에 오르기 시작',
    '예산', '90,000원', '숙소', '70,000원', '택시', '20,000원', '장소', '성산일출봉', '제주 서귀포시 성산읍',
    '해 본 사람의 한마디', '바람이 세요. 장갑이랑 핫팩은 꼭 챙겨 가세요!', '나도 해 볼래요', 'App Store에서 싶 받기'];
  assert.deepEqual(all.slice(0, order.length), order);

  const stepsOnly = texts(await page(vectors.valid[2]));
  for (const title of ['예산', '장소', '해 본 사람의 한마디']) assert.ok(!stepsOnly.includes(title), title);
});

test('TC-9: 태그는 글자 그대로 들어가고, HTML 로 넣는 코드가 없다', async () => {
  const all = texts(await page(vectors.valid[3]));
  assert.ok(all.includes('<b>&"\'</b>'));
  assert.ok(all.includes('<script>alert(1)</script>'));
  assert.ok(all.includes('<img src=x onerror=a>'));
  for (const file of ['page.js', 'codec.js', 'copy.js']) {
    const code = read(`../hosting/how-to/${file}`).replace(/\/\/.*$/gm, '');
    assert.doesNotMatch(code, /innerHTML|outerHTML|insertAdjacentHTML|document\.write|eval\(/, file);
  }
  const csp = JSON.parse(read('../firebase.json')).hosting.headers.find((item) => item.source === '/r?(.html)').headers[0].value;
  assert.match(csp, /default-src 'none'; script-src 'self'/);
});

test('TC-10: 한도와 통화가 앱과 같다', () => {
  assert.deepEqual(LIMITS, vectors.limits);
  assert.deepEqual(CURRENCIES, vectors.currencies);
});

test('TC-10: 깨졌거나 한도를 넘은 링크는 열지 않고 App Store 만 안내한다', async () => {
  for (const vector of vectors.invalid) {
    assert.equal(await decodeHowTo(vector.code), null, vector.name);
  }
  const all = await page(vectors.invalid[0]);
  assert.deepEqual(texts(all), [COPY.ko.broken, COPY.ko.brokenHint, COPY.ko.store]);
});

test('TC-10: 압축을 풀 수 없는 브라우저면 열 수 없는 링크로 본다', async () => {
  const original = globalThis.DecompressionStream;
  globalThis.DecompressionStream = undefined;
  try {
    assert.equal(await decodeHowTo(vectors.valid[0].code), null);
  } finally {
    globalThis.DecompressionStream = original;
  }
});

test('TC-11: 나도 해 볼래요는 그 사이트에 맞는 앱을 같은 코드로 연다', () => {
  assert.equal(appLink('#v1.a_b-c', 'seep-ios.web.app'), 'seep://how-to?code=v1.a_b-c');
  assert.equal(appLink('#v1.a_b-c', 'seep-dev.web.app'), 'seep-dev://how-to?code=v1.a_b-c');
});

test('R-11: 언어·금액·걸린 시간', () => {
  assert.equal(pageLanguage(['fr-FR', 'ja-JP']), 'ja');
  assert.equal(pageLanguage(['zh-TW']), 'zh-Hant');
  assert.equal(pageLanguage(['zh-CN']), 'zh-Hans');
  assert.equal(pageLanguage(['zh-Hans-HK']), 'zh-Hans');
  assert.equal(pageLanguage(['fr-FR']), 'en');
  assert.equal(money(12950, 'USD', 'en'), '$129.50');
  assert.equal(money(12900, 'USD', 'en'), '$129');
  assert.equal(money(90000, 'KRW', 'en'), '₩90,000');
  assert.equal(durationText({ years: 1, months: 2, days: 0 }, 'ko'), '1년 2개월');
  assert.equal(durationText({ years: 0, months: 0, days: 1 }, 'en'), '1 day');
  // 모든 언어가 같은 문구를 갖는다
  for (const [language, copy] of Object.entries(COPY)) assert.deepEqual(Object.keys(copy), Object.keys(COPY.ko), language);
});

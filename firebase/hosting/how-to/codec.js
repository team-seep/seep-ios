// "어떻게 이뤘어요?" 링크 풀기 (GH-221). 앱의 `HowToLink.swift`와 같은 규칙이고,
// 둘 다 `seep-iosTests/Features/HowTo/howToVectors.json`으로 테스트한다. 한쪽을 고치면 다른 쪽도 고친다.
//
// #v1.{base64url(deflate-raw(JSON))}
// JSON: e 이모지, t 제목, c 카테고리(do·get·go), s 단계, d 걸린 시간 {y,m,d}, b 예산 {c 통화, i [[이름, 금액]] 또는 t 합계},
//       p 장소 {n 이름, a 주소, y 위도, x 경도}, w 한마디
// 규칙을 하나라도 어기면 일부만 살리지 않고 링크 전체를 열지 않는다(null)

export const LIMITS = {
  code: 16_000,
  json: 10_240,
  emoji: 16,
  title: 40,
  steps: 10,
  stepTitle: 30,
  budgetItems: 10,
  budgetItemTitle: 20,
  amount: 999_999_999,
  placeName: 60,
  placeAddress: 120,
  word: 80,
};

export const CURRENCIES = ['KRW', 'USD', 'EUR', 'JPY', 'CNY', 'TWD', 'HKD', 'GBP', 'CAD', 'AUD', 'SGD'];

/** 주소의 # 뒤(또는 앱 스킴의 code 값)를 푼다. 열 수 없으면 null */
export async function decodeHowTo(fragment) {
  try {
    const code = decodeURIComponent(fragment.replace(/^#/, ''));
    if (code.length > LIMITS.code || !/^v1\.[A-Za-z0-9_-]+$/.test(code)) return null;
    const binary = atob(code.slice(3).replace(/-/g, '+').replace(/_/g, '/'));
    const json = await inflate(Uint8Array.from(binary, (char) => char.charCodeAt(0)), LIMITS.json);
    return validate(JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(json)));
  } catch {
    return null;
  }
}

/** 푼 크기가 `limit`을 넘으면 거기서 멈춘다. 작은 링크가 큰 글로 풀리는 것을 막는다 */
async function inflate(bytes, limit) {
  const reader = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate-raw')).getReader();
  const result = new Uint8Array(limit);
  let length = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) return result.subarray(0, length);
    if (length + value.length > limit) {
      await reader.cancel();
      throw new RangeError('too large');
    }
    result.set(value, length);
    length += value.length;
  }
}

function validate(raw) {
  check(isObject(raw));
  const category = raw.c;
  check(['do', 'get', 'go'].includes(category));
  const emoji = raw.e ?? '';
  check(typeof emoji === 'string' && emoji.length <= LIMITS.emoji && !hasControl(emoji));
  const steps = raw.s ?? [];
  check(Array.isArray(steps) && steps.length <= LIMITS.steps);
  return {
    emoji,
    title: text(raw.t, LIMITS.title),
    category,
    steps: steps.map((step) => text(step, LIMITS.stepTitle)),
    duration: raw.d == null ? null : duration(raw.d),
    budget: raw.b == null ? null : budget(raw.b, category),
    place: raw.p == null ? null : place(raw.p, category),
    word: raw.w == null ? null : text(raw.w, LIMITS.word),
  };
}

function duration(raw) {
  check(isObject(raw));
  const [years, months, days] = [raw.y ?? 0, raw.m ?? 0, raw.d ?? 0];
  check(isInteger(years, 0, 100) && isInteger(months, 0, 11) && isInteger(days, 0, 31));
  check(years + months + days > 0);
  return { years, months, days };
}

function budget(raw, category) {
  check(isObject(raw) && CURRENCIES.includes(raw.c));
  const rows = raw.i ?? [];
  check(Array.isArray(rows) && rows.length <= LIMITS.budgetItems);
  // 갖고 싶은 것은 목표 금액만 있다
  check(category !== 'get' || rows.length === 0);
  const items = rows.map((row) => {
    check(Array.isArray(row) && row.length === 2 && isInteger(row[1], 1, LIMITS.amount));
    return { title: text(row[0], LIMITS.budgetItemTitle), amount: row[1] };
  });
  // 항목이 있으면 합계는 적힌 값을 믿지 않고 다시 더한다
  const total = items.length > 0
    ? Math.min(items.reduce((sum, item) => sum + item.amount, 0), LIMITS.amount)
    : raw.t;
  check(isInteger(total, 1, LIMITS.amount));
  return { currency: raw.c, total, items };
}

function place(raw, category) {
  check(isObject(raw) && category === 'go');
  check(isNumber(raw.y, 90) && isNumber(raw.x, 180));
  return {
    name: text(raw.n, LIMITS.placeName),
    address: raw.a == null ? '' : text(raw.a, LIMITS.placeAddress),
    latitude: raw.y,
    longitude: raw.x,
  };
}

function text(value, limit) {
  check(typeof value === 'string' && value.trim() !== '' && !hasControl(value) && characterCount(value) <= limit);
  return value;
}

/** 사람이 세는 글자 수(Swift `String.count`). `Intl.Segmenter`가 없는 브라우저는 10KB 제한만으로 막는다 */
function characterCount(value) {
  if (!Intl.Segmenter) return 0;
  return [...new Intl.Segmenter('en', { granularity: 'grapheme' }).segment(value)].length;
}

const hasControl = (value) => /[\p{Cc}\u2028\u2029]/u.test(value);
const isObject = (value) => typeof value === 'object' && value !== null && !Array.isArray(value);
const isInteger = (value, min, max) => Number.isInteger(value) && value >= min && value <= max;
const isNumber = (value, limit) => typeof value === 'number' && Math.abs(value) <= limit;

function check(condition) {
  if (!condition) throw new TypeError('invalid');
}

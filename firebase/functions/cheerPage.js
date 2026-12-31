import { cheerKinds } from './cheer.js';
import { escapeHtml } from './invitePage.js';

const APP_ID = '1559479928';
const CONTACT = 'dbgustlr92@gmail.com';
const DAY = 24 * 60 * 60 * 1000;

const COPY = {
  ko: {
    pageTitle: '친구가 응원을 기다려요',
    description: '싶 · 하고 싶은 걸 적는 앱',
    brand: '싶',
    tagline: '하고 싶은 걸 적는 앱',
    lead: { category_want_to_do: '친구가 하고 싶은 것', category_want_to_get: '친구가 갖고 싶은 것', category_want_to_go: '친구가 가고 싶은 곳' },
    finished: (date) => `이뤘어요! · ${date}`,
    doing: (days) => `하고 있어요 · ${days}일째`,
    steps: '단계',
    ask: '응원 한 번 보내 줄래요?',
    askFinished: '축하 한 번 보내 줄래요?',
    kinds: { cheer: '힘내요', cando: '할 수 있어요', congrats: '축하해요' },
    sent: '응원을 보냈어요! 보낸 사람 이름은 보이지 않아요',
    anonymous: '보낸 사람 이름은 보이지 않아요',
    invite: '나도 하고 싶은 걸 적어 볼까요?',
    store: 'App Store에서 싶 받기',
    report: '이 페이지 신고하기',
    reportSubject: '[싶] 응원 링크 신고',
    gone: '더 이상 볼 수 없는 싶이에요',
    far: '먼훗날',
    period: { month: '이번 달 안', year: '올해 안', next: '내년까지', monthOver: '이번 달이 지났어요', yearOver: '올해가 지났어요' },
  },
  en: {
    pageTitle: 'A friend is waiting for a cheer',
    description: 'Seep · Write down what you want to do',
    brand: 'Seep',
    tagline: 'Write down what you want to do',
    lead: { category_want_to_do: 'Your friend wants to do', category_want_to_get: 'Your friend wants to get', category_want_to_go: 'Your friend wants to go' },
    finished: (date) => `Did it! · ${date}`,
    doing: (days) => `Working on it · Day ${days}`,
    steps: 'Steps',
    ask: 'Send a cheer?',
    askFinished: 'Say congrats?',
    kinds: { cheer: 'Keep going', cando: 'You can do it', congrats: 'Congrats' },
    sent: "Cheer sent! Your name isn't shown",
    anonymous: "Your name isn't shown",
    invite: 'Want to write down your own?',
    store: 'Get Seep on the App Store',
    report: 'Report this page',
    reportSubject: '[Seep] Report a cheer link',
    gone: 'This wish is no longer available',
    far: 'Someday',
    period: { month: 'This month', year: 'This year', next: 'By next year', monthOver: 'Month is over', yearOver: 'Year is over' },
  },
};

/** 주인 기기 시간대의 오늘(YYYY-MM-DD). 시간대를 모르면 한국 */
function today(now, timeZone) {
  const format = (zone) => new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(now);
  try {
    return format(timeZone);
  } catch {
    return format('Asia/Seoul');
  }
}

function dayDiff(from, to) {
  return Math.round((Date.parse(to) - Date.parse(from)) / DAY);
}

/** 홈 뱃지(DdayBadgeStyle·SoftDeadline)와 같은 문구·색. 날짜가 없으면 null */
export function ddayBadge(link, day, copy) {
  if (!link.ddayDate) return null;
  const left = dayDiff(day, link.ddayDate);
  const tone = left < 0 ? 'past' : left < 8 ? 'urgent' : left < 31 ? 'soon' : 'later';
  return { text: periodText(link, day, left, copy.period) ?? ddayText(left, copy), tone };
}

function periodText(link, day, left, period) {
  if (!['month', 'year', 'next_year'].includes(link.softDeadline)) return null;
  if (left < 0) return link.softDeadline === 'month' ? period.monthOver : period.yearOver;
  if (link.softDeadline === 'month') return link.ddayDate.slice(0, 7) === day.slice(0, 7) ? period.month : null;
  const years = Number(link.ddayDate.slice(0, 4)) - Number(day.slice(0, 4));
  return years === 0 ? period.year : years === 1 ? period.next : null;
}

function ddayText(left, copy) {
  if (left > 365) return copy.far;
  if (left === 0) return 'D-Day';
  return left < 0 ? `D+${-left}` : `D-${left}`;
}

function dateText(date, language) {
  return new Intl.DateTimeFormat(language, { timeZone: 'UTC', year: 'numeric', month: 'long', day: 'numeric' }).format(Date.parse(date));
}

function statusLine(link, day, language, copy) {
  if (link.finishedDate) return `<div class="status"><span class="dot"></span>${copy.finished(dateText(link.finishedDate, language))}</div>`;
  const badge = ddayBadge(link, day, copy);
  // 주인 시계가 앞서 있어도 0일째·음수로 보이지 않게 한다
  const days = link.startedDate ? Math.max(dayDiff(link.startedDate, day), 0) + 1 : 0;
  const parts = [
    badge ? `<span class="badge ${badge.tone}">${badge.text}</span>` : '',
    days ? `<span class="dot"></span>${copy.doing(days)}` : '',
  ].join('');
  return parts ? `<div class="status">${parts}</div>` : '';
}

function wishCard(link, day, language, copy) {
  const steps = link.stepsTotal > 0
    ? `<div class="steps">${copy.steps} <strong>${link.stepsDone}/${link.stepsTotal}</strong></div>
<div class="bar"><span style="width:${Math.min(100, (link.stepsDone / link.stepsTotal) * 100)}%"></span></div>`
    : '';
  return `<section class="card">
<p class="lead">${copy.lead[link.category] ?? copy.lead.category_want_to_do}</p>
<div class="emoji">${escapeHtml(link.emoji)}</div>
<h1>${escapeHtml(link.title)}</h1>
${statusLine(link, day, language, copy)}
${steps}
</section>`;
}

function cheerForm(link, myKind, copy) {
  const kinds = cheerKinds(link);
  const buttons = kinds.map((kind) => `<button name="kind" value="${kind}" aria-pressed="${kind === myKind}">${copy.kinds[kind]}</button>`).join('');
  return `<h2>${link.finishedDate ? copy.askFinished : copy.ask}</h2>
<form method="post">${buttons}</form>
<p class="note" role="status">${kinds.includes(myKind) ? copy.sent : copy.anonymous}</p>`;
}

/** 링크를 받은 친구가 보는 페이지. 스크립트가 없어 메신저 안 브라우저에서도 같게 동작한다. `page`가 null 이면 끊긴 링크 */
export function renderCheerPage({ page, linkId, language = 'ko', now = new Date() }) {
  const copy = COPY[language] ?? COPY.en;
  const store = `<a class="cta" href="https://apps.apple.com/app/id${APP_ID}">${copy.store}</a>`;
  const report = `mailto:${CONTACT}?subject=${encodeURIComponent(`${copy.reportSubject} ${linkId}`)}`;
  const body = page
    ? `${wishCard(page.link, today(now, page.link.timeZone), language, copy)}
${cheerForm(page.link, page.myKind, copy)}
<p class="invite">${copy.invite}</p>
${store}
<a class="report" href="${escapeHtml(report)}">${copy.report}</a>`
    : `<h1 class="gone">${copy.gone}</h1>
${store}`;
  // 메신저 미리보기에 남의 제목이 퍼지지 않게 고정 문구만 쓴다
  return `<!doctype html>
<html lang="${language}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="robots" content="noindex">
<meta name="apple-itunes-app" content="app-id=${APP_ID}">
<title>${copy.pageTitle}</title>
<meta property="og:title" content="${copy.pageTitle}">
<meta property="og:description" content="${copy.description}">
<style>
/* 색은 앱 SeepColors 와 같은 값 */
:root { color-scheme: light dark; --bg: #f6f7f9; --card: #fff; --text: #333; --sub: #828993; --track: #e1e3e7;
  --blue: #3ea3fe; --blue-bg: #ecf3fa; --green: #38ca4f; --green-bg: #e7fbea; --red-bg: #ffeceb; }
@media (prefers-color-scheme: dark) { :root { --bg: #141517; --card: #232427; --text: #f1f2f4; --sub: #9aa0a8; --track: #34363b;
  --blue: #5cb2ff; --blue-bg: #1b2a3a; --green: #4fd765; --green-bg: #1c3322; --red-bg: #3b2220; } }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--text); font: 400 16px/1.5 -apple-system, BlinkMacSystemFont, "Apple SD Gothic Neo", sans-serif; -webkit-text-size-adjust: 100%; }
main { max-width: 480px; margin: 0 auto; padding: 24px 20px calc(32px + env(safe-area-inset-bottom)); word-break: keep-all; overflow-wrap: anywhere; }
p, h1, h2 { margin: 0; }
.brand { color: var(--sub); font-size: 14px; }
.brand strong { color: var(--text); margin-right: 4px; }
.card { background: var(--card); border-radius: 16px; padding: 20px; margin: 12px 0 24px; }
.lead, .steps, .status { color: var(--sub); font-size: 14px; }
.emoji { font-size: 44px; line-height: 1.2; margin: 12px 0 8px; }
h1 { font-size: 24px; line-height: 1.35; }
h2 { font-size: 17px; }
.status { display: flex; flex-wrap: wrap; align-items: center; gap: 8px; margin-top: 8px; }
.dot { width: 7px; height: 7px; border-radius: 50%; background: #66df1b; }
.badge { font-size: 12px; font-weight: 700; padding: 3px 8px; border-radius: 5px; }
.later { color: var(--blue); background: var(--blue-bg); }
.soon { color: var(--green); background: var(--green-bg); }
.urgent { color: #ff5c52; background: var(--red-bg); }
.past { color: #e773e2; background: rgba(231, 115, 226, .15); }
.steps { margin-top: 20px; }
.steps strong { color: var(--text); }
.bar { height: 4px; border-radius: 2px; background: var(--track); margin-top: 8px; overflow: hidden; }
.bar span { display: block; height: 100%; border-radius: 2px; background: #66df1b; }
form { display: flex; gap: 10px; margin: 14px 0 10px; }
button { flex: 1; min-height: 48px; padding: 8px; border: 0; border-radius: 24px; background: var(--card); color: var(--text); font: inherit; font-weight: 700; cursor: pointer; }
button[aria-pressed="true"] { background: #66df1b; color: #fff; }
.note, .invite { color: var(--sub); text-align: center; font-size: 13px; }
.invite { font-size: 15px; margin-top: 28px; }
.cta { display: block; margin-top: 12px; padding: 12px 20px; border-radius: 25px; background: #66df1b; color: #fff; font-size: 17px; font-weight: 800; text-align: center; text-decoration: none; }
.report { display: block; padding: 16px; color: var(--sub); font-size: 13px; text-align: center; }
.gone { font-size: 22px; margin: 48px 0 28px; text-align: center; }
</style>
</head>
<body><main>
<p class="brand"><strong>${copy.brand}</strong>${copy.tagline}</p>
${body}
</main></body>
</html>
`;
}

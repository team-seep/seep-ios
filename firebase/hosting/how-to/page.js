// "어떻게 이뤘어요?" 읽기 페이지 (GH-221 R-8 ~ R-11). 내용은 주소의 # 뒤에만 있고 서버로 가지 않는다.
// 친구가 쓴 글은 textContent 로만 넣는다 — innerHTML 을 쓰지 않는다 (TC-9)
import { decodeHowTo } from './codec.js';
import { COPY, durationText, money, pageLanguage } from './copy.js';

const APP_STORE = 'https://apps.apple.com/app/id1559479928?ct=how_to&mt=8';
const REPORT_EMAIL = 'dbgustlr92@gmail.com';

export function appLink(fragment, hostname) {
  // 운영 도메인에서만 운영 앱을 연다. 개발 사이트·에뮬레이터는 개발 앱이다
  const scheme = hostname === 'seep-ios.web.app' ? 'seep' : 'seep-dev';
  return `${scheme}://how-to?code=${encodeURIComponent(decodeURIComponent(fragment.replace(/^#/, '')))}`;
}

function node(document, tag, className, text) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  if (text != null) element.textContent = text;
  return element;
}

function link(document, className, text, href) {
  const element = node(document, 'a', className, text);
  element.href = href;
  return element;
}

function section(document, title, detail, body) {
  const element = node(document, 'section');
  const heading = node(document, 'h2');
  heading.append(node(document, 'span', '', title));
  if (detail != null) heading.append(node(document, 'strong', '', detail));
  element.append(heading, body);
  return element;
}

/** 풀린 내용을 화면 요소 목록으로. `plan`이 null 이면 "열 수 없는 링크예요" */
export function render(document, plan, { language, location }) {
  const copy = COPY[language];
  if (!plan) {
    return [
      node(document, 'h1', 'broken', copy.broken),
      node(document, 'p', 'hint', copy.brokenHint),
      link(document, 'cta', copy.store, APP_STORE),
    ];
  }

  const elements = [node(document, 'p', 'lead', copy.lead)];
  if (plan.emoji) {
    const emoji = node(document, 'div', 'emoji', plan.emoji);
    emoji.setAttribute('aria-hidden', 'true');
    elements.push(emoji);
  }
  elements.push(node(document, 'h1', '', plan.title));

  const chips = node(document, 'div', 'chips');
  if (plan.duration) chips.append(node(document, 'span', 'chip blue', copy.took(durationText(plan.duration, language))));
  chips.append(node(document, 'span', 'chip', copy.category[plan.category]));
  elements.push(chips);

  if (plan.steps.length > 0) {
    const list = node(document, 'ol', 'card');
    // list-style 을 끄면 VoiceOver 가 목록으로 읽지 않는다
    list.setAttribute('role', 'list');
    plan.steps.forEach((step, index) => {
      const row = node(document, 'li');
      row.append(node(document, 'span', 'number', String(index + 1)), node(document, 'span', '', step));
      list.append(row);
    });
    elements.push(section(document, copy.steps, String(plan.steps.length), list));
  }

  if (plan.budget) {
    const { currency, total, items } = plan.budget;
    const list = node(document, 'ul', items.length > 0 ? 'card' : 'empty');
    list.setAttribute('role', 'list');
    items.forEach((item) => {
      const row = node(document, 'li', 'between');
      row.append(node(document, 'span', '', item.title), node(document, 'span', 'sub', money(item.amount, currency, language)));
      list.append(row);
    });
    const element = section(document, copy.budget, money(total, currency, language), list);
    element.className = 'budget';
    elements.push(element);
  }

  if (plan.place) {
    const card = node(document, 'div', 'card text');
    card.append(node(document, 'div', '', plan.place.name));
    if (plan.place.address) card.append(node(document, 'div', 'sub', plan.place.address));
    elements.push(section(document, copy.place, null, card));
  }

  if (plan.word) elements.push(section(document, copy.word, null, node(document, 'p', 'card text', plan.word)));

  const mail = `mailto:${REPORT_EMAIL}?subject=${encodeURIComponent(copy.reportSubject)}&body=${encodeURIComponent(copy.reportBody(location.href))}`;
  const footer = node(document, 'p', 'footer');
  footer.append(node(document, 'span', '', `${copy.friend} · `), link(document, '', copy.report, mail));
  elements.push(
    link(document, 'cta', copy.open, appLink(location.hash, location.hostname)),
    link(document, 'link', copy.store, APP_STORE),
    node(document, 'p', 'hint', copy.hint),
    footer,
  );
  return elements;
}

async function show() {
  const language = pageLanguage(navigator.languages ?? [navigator.language ?? '']);
  document.documentElement.lang = language;
  const plan = await decodeHowTo(location.hash);
  document.getElementById('page').replaceChildren(...render(document, plan, { language, location }));
}

if (typeof document !== 'undefined') {
  show();
  addEventListener('hashchange', show);
}

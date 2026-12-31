// "어떻게 이뤘어요?" 페이지 문구 (GH-221 R-11). 앱이 지원하는 언어(ko·en·ja·zh-Hans·zh-Hant), 그 밖은 영어.
// 카테고리 이름은 앱 문구(`Localization.xcstrings`), 용어·어조는 docs/i18n/TRANSLATION.md 를 따른다

export const COPY = {
  ko: {
    lead: '친구가 이룬 방법이에요',
    took: (duration) => `${duration} 걸렸어요`,
    category: { do: '하고 싶은 것', get: '갖고 싶은 것', go: '가고 싶은 곳' },
    steps: '순서',
    budget: '예산',
    place: '장소',
    word: '해 본 사람의 한마디',
    open: '나도 해 볼래요',
    store: 'App Store에서 싶 받기',
    hint: '앱이 없으면 싶을 받은 다음 이 링크를 다시 눌러 주세요.',
    friend: '친구가 쓴 글이에요',
    report: '신고하기',
    reportSubject: '[싶 신고] 친구가 보낸 방법',
    reportBody: (link) => `어떤 점이 문제인지 적어 주세요.\n\n신고할 링크:\n${link}`,
    broken: '열 수 없는 링크예요',
    brokenHint: '링크가 잘렸거나 이 브라우저에서 열 수 없어요. 보낸 친구에게 다시 부탁해 주세요.',
  },
  en: {
    lead: 'How a friend made it happen',
    took: (duration) => `Took ${duration}`,
    category: { do: 'Things to do', get: 'Things to get', go: 'Places to go' },
    steps: 'Steps',
    budget: 'Budget',
    place: 'Place',
    word: 'A tip from someone who did it',
    open: "I'll try it too",
    store: 'Get Seep on the App Store',
    hint: "Don't have the app? Get Seep, then tap this link again.",
    friend: 'Written by a friend',
    report: 'Report',
    reportSubject: '[Seep report] A shared how-to',
    reportBody: (link) => `Tell us what's wrong.\n\nLink to report:\n${link}`,
    broken: "This link can't be opened",
    brokenHint: "The link may be cut off, or this browser can't open it. Ask your friend to send it again.",
  },
  ja: {
    lead: '友だちが叶えた方法です',
    took: (duration) => `${duration}かかりました`,
    category: { do: 'やりたいこと', get: 'ほしいもの', go: '行きたい場所' },
    steps: '順番',
    budget: '予算',
    place: '場所',
    word: 'やってみた人のひとこと',
    open: '私もやってみる',
    store: 'App StoreでSeepを入手',
    hint: 'アプリがない場合は、Seepを入手してからもう一度このリンクをタップしてください。',
    friend: '友だちが書いた文章です',
    report: '報告する',
    reportSubject: '[Seep 報告] 友だちから届いた方法',
    reportBody: (link) => `問題の内容を書いてください。\n\n報告するリンク:\n${link}`,
    broken: '開けないリンクです',
    brokenHint: 'リンクが途中で切れているか、このブラウザでは開けません。友だちにもう一度送ってもらってください。',
  },
  'zh-Hans': {
    lead: '这是朋友实现的方法',
    took: (duration) => `用了${duration}`,
    category: { do: '想做的事', get: '想要的东西', go: '想去的地方' },
    steps: '步骤',
    budget: '预算',
    place: '地点',
    word: '过来人的一句话',
    open: '我也想试试',
    store: '在 App Store 获取 Seep',
    hint: '还没有 App？获取 Seep 后，请再点一次这个链接。',
    friend: '这是朋友写的内容',
    report: '举报',
    reportSubject: '[Seep 举报] 朋友分享的方法',
    reportBody: (link) => `请写下有什么问题。\n\n要举报的链接：\n${link}`,
    broken: '无法打开这个链接',
    brokenHint: '链接可能不完整，或者此浏览器无法打开。请让朋友再发一次。',
  },
  'zh-Hant': {
    lead: '這是朋友實現的方法',
    took: (duration) => `花了${duration}`,
    category: { do: '想做的事', get: '想要的東西', go: '想去的地方' },
    steps: '步驟',
    budget: '預算',
    place: '地點',
    word: '過來人的一句話',
    open: '我也想試試',
    store: '在 App Store 取得 Seep',
    hint: '還沒有 App？取得 Seep 後，請再點一次這個連結。',
    friend: '這是朋友寫的內容',
    report: '檢舉',
    reportSubject: '[Seep 檢舉] 朋友分享的方法',
    reportBody: (link) => `請寫下有什麼問題。\n\n要檢舉的連結：\n${link}`,
    broken: '無法打開這個連結',
    brokenHint: '連結可能不完整，或是此瀏覽器無法打開。請朋友再傳一次。',
  },
};

/** 브라우저가 원하는 언어 가운데 처음으로 지원하는 것. 없으면 영어 */
export function pageLanguage(languages) {
  for (const tag of languages) {
    const lower = tag.toLowerCase();
    if (/^zh\b/.test(lower)) return !/hans/.test(lower) && /hant|-(tw|hk|mo)\b/.test(lower) ? 'zh-Hant' : 'zh-Hans';
    const base = lower.split('-')[0];
    if (base === 'ko' || base === 'ja' || base === 'en') return base;
  }
  return 'en';
}

/** 앱의 `AmountFormatter.money`와 같은 표기: 한국어 원화는 "90,000원", 소수점 아래가 0이면 줄인다 */
export function money(amount, currency, language) {
  if (currency === 'KRW' && language === 'ko') return `${new Intl.NumberFormat('ko').format(amount)}원`;
  const digits = currency === 'KRW' || currency === 'JPY' ? 0 : 2;
  const unit = 10 ** digits;
  return new Intl.NumberFormat(language, {
    style: 'currency',
    currency,
    minimumFractionDigits: amount % unit === 0 ? 0 : digits,
    maximumFractionDigits: digits,
  }).format(amount / unit);
}

/** "1년 5개월" · "3 days" */
export function durationText({ years, months, days }, language) {
  const parts = [[years, 'year'], [months, 'month'], [days, 'day']].filter(([value]) => value > 0);
  const separator = { ko: ' ', en: ', ' }[language] ?? '';
  return parts
    .map(([value, unit]) => new Intl.NumberFormat(language, { style: 'unit', unit, unitDisplay: 'long' }).format(value))
    .join(separator);
}

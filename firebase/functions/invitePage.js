import { INVITES, MAX_MEMBERS, SHARED_WISHES } from './together.js';

const APP_STORE = 'https://apps.apple.com/app/id1559479928';

const COPY = {
  ko: {
    title: (name) => `${name}님이 같이 이루자고 해요`,
    store: 'App Store에서 싶 받기',
    open: '앱에서 열기',
    hint: '싶을 설치하고 로그인한 다음, 이 링크를 다시 눌러 주세요.',
    goneTitle: '더 이상 쓸 수 없는 초대예요',
    goneHint: '초대 링크는 7일 동안 한 사람만 쓸 수 있어요. 보낸 사람에게 새 링크를 부탁해 주세요.',
    description: '싶 · 하고 싶은 일을 둘이 함께 체크해요',
  },
  en: {
    title: (name) => `${name} wants to do this with you`,
    store: 'Get Seep on the App Store',
    open: 'Open in the app',
    hint: 'Install Seep, sign in, then tap this link again.',
    goneTitle: 'This invite is no longer available',
    goneHint: 'An invite link works for 7 days and for one person. Ask the sender for a new one.',
    description: 'Seep · Check off a wish together',
  },
};

/** 링크를 받은 사람에게 보일 초대. 만료·사용됨·취소·정원이 찬 초대면 null (앱의 수락 조건과 같다) */
export async function loadInvite({ db, token, now = new Date() }) {
  if (!/^[A-Za-z0-9]{22}$/.test(token ?? '')) return null;
  const invite = await db.collection(INVITES).doc(token).get();
  if (!invite.exists || invite.get('usedAt') || invite.get('expiresAt').toMillis() <= now.getTime()) return null;
  const shared = await db.collection(SHARED_WISHES).doc(invite.get('sharedWishId')).get();
  if (!shared.exists || shared.get('memberUids').length >= MAX_MEMBERS) return null;
  return { inviterName: invite.get('inviterName'), title: invite.get('title'), emoji: invite.get('emoji') };
}

export function escapeHtml(text) {
  return String(text).replace(/[&<>"']/g, (char) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[char]);
}

/** 앱이 없는 사람이 보는 초대 페이지. 초대 문서의 이름·제목·이모지만 나간다 */
export function renderInvitePage({ invite, token, language = 'ko', scheme = 'seep' }) {
  const copy = COPY[language] ?? COPY.en;
  const title = invite ? copy.title(escapeHtml(invite.inviterName)) : copy.goneTitle;
  const wish = invite ? `${escapeHtml(invite.emoji)} ${escapeHtml(invite.title)}`.trim() : '';
  const body = invite
    ? `<h1>${title}</h1>
<div class="card"><span class="emoji">${escapeHtml(invite.emoji)}</span><strong>${escapeHtml(invite.title)}</strong></div>
<a class="cta" href="${APP_STORE}">${copy.store}</a>
<a class="link" href="${scheme}://together?token=${encodeURIComponent(token)}">${copy.open}</a>
<p>${copy.hint}</p>`
    : `<h1>${title}</h1>
<p>${copy.goneHint}</p>
<a class="cta" href="${APP_STORE}">${copy.store}</a>`;
  return `<!doctype html>
<html lang="${language}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${title}</title>
<meta property="og:title" content="${title}">
<meta property="og:description" content="${wish || copy.description}">
<style>
:root { color-scheme: light dark; --bg: #f7f7f7; --card: #fff; --text: #222; --sub: #6d6d6d; }
@media (prefers-color-scheme: dark) { :root { --bg: #111; --card: #1f1f1f; --text: #f2f2f2; --sub: #a5a5a5; } }
body { margin: 0; background: var(--bg); color: var(--text); font-family: -apple-system, "Apple SD Gothic Neo", sans-serif; }
main { max-width: 420px; margin: 0 auto; padding: 72px 24px 40px; text-align: center; }
h1 { font-size: 22px; line-height: 1.4; margin: 0 0 24px; word-break: keep-all; }
.card { background: var(--card); border-radius: 16px; padding: 28px 20px; margin-bottom: 28px; }
.card strong { display: block; font-size: 18px; overflow-wrap: anywhere; }
.emoji { display: block; font-size: 44px; margin-bottom: 12px; }
.cta { display: block; background: #66df1b; color: #fff; font-weight: 800; font-size: 17px; line-height: 50px; border-radius: 25px; text-decoration: none; }
.link { display: block; color: #2fa8f9; font-weight: 600; padding: 16px; text-decoration: none; }
p { color: var(--sub); font-size: 14px; line-height: 1.6; word-break: keep-all; }
</style>
</head>
<body><main>${body}</main></body>
</html>
`;
}

export function pageLanguage(header) {
  return /^\s*ko\b/i.test(header ?? '') || !header ? 'ko' : 'en';
}

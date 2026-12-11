---
name: seep-idea-scout
description: seep(싶) 위시리스트 앱의 새 기능 기획안을 1개 조사·작성해 GitHub Issue(라벨 idea)로 올린다. 경쟁 앱 분석 / 이종 분야 융합 / 멀티소스 리서치 중 하나를 순환하며, 새로 저장하는 사용자 데이터는 로그인 사용자에게 서버(Firebase)에도 저장되도록 "서버 저장" 설계까지 적는다. 다른 사용자와 주고받는 기획(공유 링크·선물 예약·같이 이루기·응원)도 후보이며 그때는 규칙·공개 범위·신고 차단을 적는다. "기획 추천해줘", "아이디어 하나 뽑아줘", "seep 기획안", 매일 스케줄 실행에서 사용.
---

# seep 기획 추천

한 번 실행에 **기획안 1개**를 만든다. 사람이 승인(`approved` 라벨)하기 전까지는 기획안일 뿐이며, 이 스킬은 코드를 건드리지 않는다.
프로세스 전체는 `docs/process/planning.md`.

## 0. 준비

```bash
cd /Users/hyunsikyoo/Documents/Github/seep-ios
git fetch -q origin
```
사용자의 작업 트리·브랜치는 건드리지 않는다(checkout 금지). 코드는 `git show origin/develop:{경로}` / `git ls-tree -r --name-only origin/develop`로 읽는다.

## 1. 이번 회차 방식 고르기 (순환)

직전 기획 이슈의 출처 라벨을 보고 다음 방식으로 넘어간다: `src:competitor` → `src:fusion` → `src:research` → 다시 `src:competitor`.

```bash
gh issue list -R team-seep/seep-ios --label idea --state all --limit 1 --json number,labels --jq '.[0].labels[].name'
```
기획 이슈가 하나도 없으면 `src:competitor`부터 시작한다.

## 2. 현재 앱 파악 (중복 방지)

- `CLAUDE.md`의 "디렉터리 구조"와 `seep-ios/Screens/*`·`seep-ios/Services/*`를 훑어 **이미 있는 기능**을 목록으로 만든다 (카테고리 3종, D-day·알림, 해시태그·메모·이모지, 완료/완료 취소, 정렬·완료만 보기·리스트/그리드, 사진 공유, 위젯 4종 등).
- 기존 기획을 전부 읽는다. 열린 것, 승인된 것, 닫힌 것 모두. **반려 사유(닫힌 이슈의 마지막 코멘트)는 다음 추천의 제약으로 쓴다.**
  ```bash
  gh issue list -R team-seep/seep-ios --label idea --state all --limit 100 --json number,title,state,labels,comments
  ```
- 이미 있는 기능, 기존 기획과 같거나 거의 같은 아이디어는 버린다.

## 3. 방식별 조사

웹 검색과 페이지 읽기로 조사한다. 출처 링크를 2개 이상 남긴다.
2단계에서 읽은 최근 기획이 모두 혼자 쓰는 기능이면, 이번 회차는 다른 사용자와 주고받는 기획(§4 "다른 사용자")을 우선 고려한다.

### src:competitor — 경쟁 앱 분석
- 대상: 위시리스트·버킷리스트·D-day·할 일·목표 앱 (국내외 앱스토어 상위권). 매 회차 다른 앱 1~2개를 고른다.
- 앱스토어 설명, 스크린샷 설명, 최근 업데이트 노트, 리뷰에서 반복되는 칭찬을 본다.
- **seep에 없는 기능** 중 seep의 정체성("진짜 나를 위해 하고 싶은 것")에 맞는 것 하나를 고른다.

### src:fusion — 이종 분야 융합
- 위시리스트와 접점이 없는 분야 하나를 고른다. 예: 게임(퀘스트·업적·스킬트리), 피트니스(스트릭·링), 가계부(저축 목표), 여행(지도 핀·스탬프), 다이어리(회고), 수집(도감·카드), 음악(플레이리스트), 요리(레시피 단계).
- 그 분야의 **메커니즘** 하나를 뽑아 위시에 접목한다. 표면 기능을 그대로 베끼지 않는다.
- 예: "도감" → 완료한 위시가 카테고리별 도감 칸을 채움 / "스트릭" → 위시 진행 체크인 연속일

### src:research — 멀티소스 리서치
- 커뮤니티(레딧, 국내 커뮤니티), 트렌드 글, 앱스토어 리뷰, 블로그에서 "버킷리스트·위시리스트를 어떻게 관리하는지 / 무엇이 불편한지"를 3곳 이상 조사한다.
- 공통으로 나오는 니즈 하나를 기획으로 만든다.

## 4. 서버 저장 (반드시 적는다)

싶은 서버가 있다(GH-93, Firebase Auth·Firestore·Storage·Functions — `docs/architecture/server-sync-design.md`). 기획이 서버 없이 되어야 할 필요는 없다. 대신 **기획이 새로 저장하는 사용자 데이터는 로그인 사용자에게 서버에도 저장(동기화)** 되어야 한다. 설계 문서를 먼저 읽고 아래 원칙에 맞춘다.

- **로컬 GRDB가 기준 데이터다.** 화면·위젯은 로컬 DB만 읽고 쓰고, 서버는 아웃박스 트리거로 뒤따라온다. 네트워크가 없어도 기능이 그대로 동작해야 한다.
- **비회원은 로컬만으로 그대로 동작한다.** 로그인이 필요한 부분(다른 기기에서 보기 등)은 비회원에게 안내만 한다. 로그인을 권하는 팝업은 넣지 않는다.
- **새 데이터를 어디에 두나** (설계 §4·§4.1 체크리스트)
  | 데이터 | 서버 위치 | 할 일 |
  |---|---|---|
  | 위시 하나에 값 하나 | 기존 `wishes/{wishId}` 문서 필드 (로컬 `wish` 컬럼 이름 그대로) | 기본값 있는 컬럼 추가 마이그레이션. 동기화·규칙 변경 없음 |
  | 위시 하나에 여러 줄(기록·히스토리·체크인 …) | 새 최상위 컬렉션 `wishXxxs/{id}` (하위 컬렉션 아님) | 새 레코드(UUID PK·`wishId`·`updatedAt`·`deletedAt`, UNIQUE 금지) + 아웃박스 트리거 마이그레이션 + `SyncCollection`·`syncedTableNames` + `firestore.rules` 컬렉션 목록·인덱스·TTL + `eraseUserData` 목록 |
  | 위시와 무관한 내 데이터(전역 기록 등) | 먼저 위시 하위로 둘 수 있는지 본다. 안 되면 `users/{uid}` 아래 — 설계 확장이 필요하므로 크기 L | 설계 문서 갱신 포함 |
  | 사진·파일 | Storage `wishPhotos/{uid}/…` 와 같은 모양 | 사진 아웃박스(설계 §7) 방식, `storage.rules` |
  | 기기 전용 설정(표시 옵션·정렬·위젯 모양 등 UserDefaults) | 서버에 안 둔다 | **이유**를 한 줄로 적는다(기기마다 다른 게 자연스럽다 등) |
  | 계산·표시만(저장 없음) | 없음 | "저장 없음" 한 줄 |
- 쓸 수 있는 것: 위 서버 저장에 더해 WidgetKit·App Intents·Live Activity(로컬 업데이트)·로컬 알림·기기 내 프레임워크(Vision·NaturalLanguage·MapKit·EventKit·Core ML)·Remote Config·Analytics.
- **다른 사용자와 주고받는 기획도 일반 후보다.** 서버가 생겼으니 혼자 쓰는 기능으로 한정하지 않는다. 예: 위시리스트를 친구·가족에게 링크로 보여 주기, 선물 예약("내가 살게", 주인에게는 누가 샀는지 숨김), 같이 이루기, 응원·축하 반응. 아래 "다른 사용자" 기준을 지키면 된다.
- 크기 L로 따로 표시할 것("왜 seep에 어울리나"에 비용·심사 영향을 적는다): 원격 푸시, 새 Cloud Function, 외부 유료 API·서버 AI 호출. 다른 사용자 기획도 이것들이 필요할 때만 L이다.
- 로그인 수단 추가는 설계 §12 결정(Apple 하나)과 충돌하므로 내지 않는다.

기획안에 **"서버 저장"** 절을 쓴다: 새로 저장하는 데이터 → Firestore 컬렉션/필드(또는 Storage 경로), 기존 `wishes` 필드인지 새 컬렉션인지, 비회원 동작, 마이그레이션·규칙 영향. 저장이 없으면 "저장 없음(계산·표시만)", 기기 전용이면 "기기 전용 — {이유}". 새 데이터를 저장하면 TC에 **"로그인 사용자는 다른 기기에서도 보인다(동기화)"** 를 넣는다.

### 다른 사용자와 주고받는 기획 (상호작용)

지금 서버는 "내 데이터는 나만"(`memberUids == [ownerUid]`, 멤버 변경 금지)으로 열려 있다(설계 §4 보안 규칙). 다른 사용자가 읽거나 쓰는 순간 규칙을 넓혀야 하므로 기획안에 **"다른 사용자"** 절을 따로 두고 아래를 전부 적는다.

- **컬렉션과 보안 규칙 범위**: 다른 사용자가 읽고 쓰는 컬렉션·필드(예: `sharedWishlists/{linkId}` 읽기 전용 사본, `wishReactions/{id}`, `giftReservations/{id}`)와 `firestore.rules`에서 **누가 무엇을 읽고 쓰나**(주인 / 링크를 가진 사람 / 초대된 멤버 / 아무나). 남이 내 `wishes` 문서를 직접 고치게 하지 않는다 — 별도 컬렉션이나 사본으로 둔다. 규칙 테스트(`firebase/tests`)를 TC에 넣는다.
- **공개 범위**: 기본은 비공개. 사용자가 고른 사람이나 링크를 가진 사람만 본다. 공개할 필드를 적는다(위치·"미래의 나에게" 편지·메모 같은 개인 기록은 기본 제외, 설계 §12-2). 공유 끄기(링크 끊기)와 끈 뒤 상대 화면 동작을 적는다.
- **비회원·앱 미설치 상대**: 공유하는 쪽은 로그인이 필요하면 비회원에게 안내만 한다(로그인 팝업 금지). 받는 쪽이 앱이 없거나 비회원이면 어떻게 보이나(웹 페이지·App Store 안내·로그인 없이 읽기만 등)를 적는다.
- **남이 쓴 글·사진이 보이면 신고·차단**: 다른 사용자가 만든 텍스트·사진·닉네임이 화면에 보이면 App Store 가이드라인 1.2에 따라 신고·차단·운영자 처리 경로를 요구사항에 넣는다. 정해진 반응(이모지·"응원해요" 버튼)만 있으면 그 이유를 한 줄 적는다.
- **원격 푸시·Function·비용**: 상대에게 알림을 보내야 하면 원격 푸시와 Cloud Function이 필요하다(→ L). 없이 되는 방법(앱을 열 때 확인, 로컬 알림)이 있으면 먼저 그걸로 적는다. 읽기·쓰기 횟수가 늘어나는 정도를 설계 §9 비용 가정과 비교해 한 줄 적는다.
- 같이 이루기(멤버 변경)·남의 위시 공개 피드는 설계 §11 5·6단계와 겹친다. 그 단계의 방식(멤버 변경용 Function, `publicWishes` 공개용 사본)을 따른다 — 설계 §11 참고.

크기: 읽기 전용 공유 링크·정해진 반응처럼 새 Function·원격 푸시 없이 규칙과 컬렉션 하나로 되는 가벼운 형태는 S·M일 수 있다. 새 Cloud Function이나 원격 푸시가 필요하면 L.

## 5. 크기 판단

코드를 읽고 판단한다.
- **S**: 화면 하나 안의 UI·로직, DB 레코드 변경 없음
- **M**: 화면 2개 이상 또는 DB 레코드 변경(R4 마이그레이션, 서버 저장 포함 — 새 동기화 컬렉션이면 최소 M)
- **L**: 새 프레임워크·새 타깃(위젯 추가, App Intents), 새 Cloud Function, 원격 푸시, 서버 데이터 모델 확장(§4 "크기 L로 따로 표시할 것"). 다른 사용자와 주고받는 기획은 새 Function·원격 푸시가 필요할 때만 L(§4 "다른 사용자")

사이드 프로젝트이므로 **S·M을 우선**한다. L은 다른 후보가 없을 때만.

## 6. 트래킹 이벤트 정하기

가슴속 3천원과 같은 형식(`seep-ios/log/`)으로 **기능을 실제로 쓰는지** 볼 수 있는 이벤트를 필요한 만큼(보통 1~3개) 정한다.
- 클릭: `ClickEvent(screen: .xxx, objectType: .button, objectId: .새케이스)` → GA 이벤트 `click`, 파라미터 `screen` / `object_type` / `object_id`
- 노출: `ImpressionEvent(...)` → `impression`
- 그 외: `CustomEvent(screen:, name: .새이름)` (EventName에 추가)
- 새 `objectId`·`screen` 값은 snake_case. 기존 값(`LogObjectId`, `ScreenName`)과 겹치지 않게 한다.

## 7. 디자인 (같은 테마로 제안 화면 그리기)

기획안마다 **핵심 화면 1~3장**을 그린다. 지금 앱과 구분되지 않아야 한다.

1. **디자인 시스템 읽기** — 싶 디자인 시스템 `https://claude.ai/artifact/Mhev8UMsdUZ6yEhfXfndUQ`
   - Artifact `read`(`url` 위 링크, `path`)로 `project/README.md`를 먼저 읽고, 필요한 `project/tokens.json`, `project/components/bundle.css`, 쓰려는 컴포넌트의 `project/components/<Comp>/README.md`·`preview.html`을 읽는다.
   - 바뀌는 화면의 현재 스크린샷은 디자인 시스템 에셋 `Screens` 그룹(home-list / home-grid / write / wish-detail)에 있다.
   - README의 "화면을 그릴 때" 규칙을 지킨다: 402×874pt, 토큰·컴포넌트만, SwiftUI로 구현 가능한 것만. 새 토큰이 꼭 필요하면 "새 토큰: 이름 = 값, 이유"로 따로 적는다.
2. **Design 아티팩트 만들기** — Artifact `publish`, `type_url` = `https://claude.ai/artifact/QKN21svewxgyPb6SYRqWnd`(Design), `title` = `[기획] {제목}`, 디자인 시스템은 위 링크. 생성 결과가 주는 타입 지침대로 채운다.
   - 아트보드: **Before**(현재 화면 스크린샷을 디자인 시스템에서 `from_url` + `asset_ids`로 복사) → **After 1~3**(새 화면·상태). 각 아트보드 아래 한 줄 설명.
   - 결과 링크를 기록한다. 비공개 링크라 이슈에서는 소유자만 열 수 있다.
3. **미리보기 PNG** — 이슈 본문에서 바로 보이도록 After 화면을 이미지로 만든다.
   - 같은 화면을 디자인 시스템의 `tokens.json` 값(CSS 변수)과 `bundle.css`로 HTML 한 장에 그린다(`/tmp/seep-design/GH-new/after.html`, 402px 폭, 화면 여러 장이면 가로로 나란히).
   - 렌더: `"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --disable-gpu --user-data-dir=/tmp/seep-design/chrome-profile --hide-scrollbars --force-device-scale-factor=2 --window-size={402×장수 + 간격},874 --screenshot=/tmp/seep-design/GH-new/after.png file:///tmp/seep-design/GH-new/after.html` (사용자 Chrome이 켜져 있어도 되도록 별도 `--user-data-dir`를 쓴다. 렌더한 PNG는 Read로 열어 깨짐 여부를 확인한다)
   - 업로드: 레포의 `design-previews` prerelease에 올린다(없으면 `gh release create design-previews --prerelease --title "design previews" --notes "기획안 디자인 미리보기 이미지 (코드 아님)"` 로 한 번 만든다).
     `cp /tmp/seep-design/GH-new/after.png /tmp/seep-design/GH-new/idea-{yyyymmdd}-{slug}.png && gh release upload design-previews /tmp/seep-design/GH-new/idea-{yyyymmdd}-{slug}.png --clobber -R team-seep/seep-ios` → 다운로드 URL `https://github.com/team-seep/seep-ios/releases/download/design-previews/idea-{yyyymmdd}-{slug}.png`
     업로드되는 에셋 이름은 로컬 파일명이다. `after.png#이름.png`의 `#` 뒤는 표시 라벨일 뿐이라 `after.png`로 올라가 다른 기획의 이미지를 `--clobber`로 덮어쓴다. 올린 뒤 `curl -sIL -o /dev/null -w '%{http_code}' {URL}`이 200인지 확인한다.
   - git 브랜치에 이미지를 커밋하지 않는다.
4. 디자인을 그리다 기획이 SwiftUI로 어렵거나 서버 저장 설계가 맞지 않는다는 게 드러나면 기획을 고치거나 버린다.

## 8. 이슈 작성

`.github/ISSUE_TEMPLATE/idea.yml` 형식을 따른다. 본문을 파일로 만들고 올린다.

```bash
gh issue create -R team-seep/seep-ios \
  --title "[기획] {한 줄 제목}" \
  --label idea --label "src:{competitor|fusion|research}" --label "size:{S|M|L}" \
  --body-file /tmp/seep-idea.md
```

본문:
```markdown
## 한 줄 요약
...

## 어디서 왔나
- 방식: 경쟁 앱 분석 / 이종 융합(분야: …) / 멀티소스 리서치
- 출처: [링크1](…), [링크2](…)

## 왜 seep에 어울리나
2~3줄

## 서버 저장
- 저장: 예) 위시 회고 메모 → `wish.reviewNote` 컬럼(마이그레이션 v11, 기본값 NULL) → Firestore `wishes/{wishId}.reviewNote` 필드. 규칙·인덱스 변경 없음
- 비회원: 로컬에만 저장, 그대로 동작
- (저장 없으면) 저장 없음(계산·표시만) / (기기 전용이면) 기기 전용 — {이유}

## 다른 사용자
(다른 사용자와 주고받는 기획일 때만. 아니면 "해당 없음(혼자 쓰는 기능)")
- 컬렉션·규칙: 예) `sharedWishlists/{linkId}`(공개할 필드만 담은 사본) — 주인만 쓰기, 링크 ID를 아는 사람은 로그인 없이 읽기만
- 공개 범위: 기본 비공개, 사용자가 고른 카테고리만 / 위치·편지·메모 제외 / 공유 끄면 링크가 "볼 수 없음"
- 비회원·앱 미설치 상대: …
- 신고·차단(가이드라인 1.2): 남이 쓴 글·사진이 보이면 신고·차단 경로 / 정해진 반응만이면 그 이유
- 원격 푸시·Function·비용: 없음(앱을 열 때 확인) / 필요하면 무엇과 예상 비용

## 크기 · 영향 영역
- 크기: S / M / L
- 영향: [ ] DB 스키마(R4) [ ] 서버 저장(Firestore·Storage) [ ] 다른 사용자와 주고받음(규칙·공개 범위·신고) [ ] 위젯 [ ] 로컬 알림 [ ] 딥링크 [ ] UI

## 요구사항
- ...

## 테스트 케이스 (TC) 초안
- TC-1: Given … When … Then …
- TC-2: …
- TC-n: (새 데이터를 저장하면) Given 로그인한 기기 A·B When A에서 저장 Then 동기화 후 B에서도 보인다
- TC-n: (다른 사용자와 주고받으면) Given 공유하지 않은(또는 공유를 끈) 위시 When 다른 사용자가 읽기·쓰기 시도 Then 규칙이 막는다

## 디자인
![after](https://github.com/team-seep/seep-ios/releases/download/design-previews/idea-…png)
- Design(편집·코멘트): https://claude.ai/artifact/… (Before / After)
- 새 토큰: 없음 (또는 이름 = 값, 이유)

## 트래킹 이벤트
| 이벤트 | screen | object_type | object_id / name | 언제 |
|---|---|---|---|---|
| click | home | button | pin_wish | 위시 고정 버튼 탭 |

## 승인 방법
`approved` 라벨을 달면 자동 개발이 시작됩니다. 조정할 점은 코멘트로 남겨주세요. 반려하려면 사유 한 줄과 함께 닫아주세요.
```

## 9. 결과

마지막 메시지에 이슈 링크, Design 링크, 한 줄 요약만 남긴다. 실패하면(조사 실패, 쓸 만한 후보 없음) 이슈를 만들지 말고 이유를 보고한다.

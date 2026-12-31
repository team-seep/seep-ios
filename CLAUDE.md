# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## 프로젝트 개요

**싶(seep)** 은 하고 싶은 것·갖고 싶은 것·가고 싶은 곳을 적는 위시리스트 iOS 앱입니다. 데이터는 **로컬 SQLite(GRDB)** 가 기준이고, 로그인하면 Firebase(Auth·Firestore·Storage)로 서버에도 동기화한다(GH-93, 비회원은 로컬만), App Group으로 **위젯**과 데이터를 공유하며, D-day **로컬 알림**을 예약합니다.

- 타깃: `seep-ios`(앱), `widgetExtension`(WidgetKit, SwiftUI), `shareExtension`(공유 시트 "싶에 담기", GH-130), `seep-iosTests`(XCTest), `seep-ios-dev`·`widgetExtension-dev`·`shareExtension-dev`(개발 전용 앱·위젯·공유 확장 — Xcode Cloud 개발 배포용, 소스는 앞의 것과 같다)
- iOS 18.0+. **SwiftUI + `@Observable` ViewModel**(GH-64에서 전환). UIKit은 `AppDelegate`(Firebase·DB·알림 델리게이트)만. 위젯도 SwiftUI
- 의존성: Swift Package Manager (GRDB, Firebase, 이전용 Realm) — 나머지(RxSwift·ReactorKit·SnapKit 등)는 GH-64에서 지웠다
- Git-flow, 메인 개발 브랜치 `develop`, 원격 `team-seep/seep-ios`

## 필수 명령어

```bash
make lint            # SwiftLint(새 위반만) + scripts/check-db-schema.sh — 코드 작성 후 반드시
make lint-fix        # SwiftLint 자동 수정
make test            # 유닛 테스트 + build/summary.md (결과 수·실패 목록)
make project         # project.yml → seep-ios.xcodeproj (파일 추가·삭제, 타깃·설정·스킴 변경 후)
make swiftgen        # Localization.xcstrings / xcassets 변경 후 Generated/ 갱신
make lint-baseline   # 베이스라인 재생성 (custom_rules 메시지를 바꿨을 때만)
```

빌드 (Xcode 27 / iOS 27 SDK 필요 — GH-197 기기 안 AI가 iOS 27 API를 쓴다. 최소 지원은 iOS 18):
```bash
xcodebuild build \
  -project seep-ios.xcodeproj \
  -scheme seep-ios \
  -configuration Debug \
  -destination 'platform=iOS Simulator,id=<UDID>'
```
- 시뮬레이터는 `xcrun simctl list devices available | grep iPhone`으로 먼저 확인한다. 기기명은 머신마다 다르다.
- 스킴은 `seep-ios`(Debug = dev 번들 `macgongmon.seep-ios.dev` / Release = `macgongmon.seep-ios`, 모듈명은 둘 다 `seep_ios`). `seep-ios-dev`는 개발 전용 앱 타깃 `seep-ios-dev`(모듈 `seep_ios_dev`)만 빌드한다 — 구성과 상관없이 번들 `.dev`·Dev Firebase·`dev.sqlite`·스킴 `seep-dev`이고 아카이브는 Release(최적화·dSYM). Xcode Cloud "Dev앱 배포" → 개발 앱 "싶-개발버전". `seep-ios-i18n-check`는 다국어 점검용. 위젯은 `widgetExtension` 스킴. 로컬 개발·테스트는 지금처럼 `seep-ios` 스킴(Debug).
- 개발 앱 값을 `#if DEBUG`로 고르는 코드는 `#if DEBUG || DEV_APP`으로 쓴다(`seep-ios-dev`·`widgetExtension-dev`에만 `DEV_APP`, Release 아카이브엔 `DEBUG`가 없다). 디버그 전용 기능(실행 인자 등)은 `DEBUG`만.
- 앱·위젯 타깃은 `project.yml`의 `SeepApp`·`SeepWidget` 템플릿을 같이 쓴다. 소스·의존·공통 설정은 템플릿에, 운영/개발로 다른 값(번들·`DISPLAY_NAME`·`FIREBASE_ENV`·`REALM_NAME`·`APP_URL_SCHEME`)만 타깃에 적는다.
- **프로젝트 파일은 XcodeGen이 만든다(GH-112, R10).** 원본은 루트 `project.yml`이고 `seep-ios.xcodeproj`는 `make project`(고정 버전 XcodeGen, `scripts/xcodegen.sh`)로 만든다. `project.pbxproj`·스킴을 직접 고치지 않는다. 둘 다 커밋하고, 다르면 CI "프로젝트 드리프트"가 실패한다.
  - 동기화 폴더(넣기만 하면 된다): `seep-ios/DesignSystem`(앱·위젯), `seep-ios/AppShell`(앱), `seep-ios/Screens`(앱), `seep-ios/model/Error`(앱·위젯), `seep-ios/log`(앱), `seep-iosTests/Features`·`seep-iosTests/Log`(테스트).
  - 그 밖의 폴더(`seep-ios/` 아래·`widget/`·`seep-iosTests/`)는 파일을 넣고 `make project`만 하면 그 폴더의 타깃에 들어간다.
  - 위젯과 같이 쓰는 파일(`WishDTO`, `AppLanguage` 등)은 `project.yml`의 `widgetExtension` sources 목록에 경로를 더한다.
  - 공유 확장(`share-extension/` 진입점 + `seep-ios/Screens/ShareWish/`)이 쓰는 앱 파일은 `project.yml`의 `SeepShare` 템플릿 sources에 경로를 더한다. 확장은 Firebase를 띄우지 않고 App Group DB에 `ShareWishRepository`로 쓰며, 로그는 `PendingLogQueue`에 쌓았다가 앱이 활성화될 때 보낸다.
- DB는 GRDB 7.11.1(App Group `dev.sqlite`/`default.sqlite`, GH-79). Realm 20.0.6은 GH-79 이전 데이터를 1회 옮기는 데만 남아 있다(`Repository/LegacyRealm/`). CI 유닛 테스트는 `xcode-27` 러너(GH-197 기기 안 AI가 iOS 27 SDK를 쓴다, Xcode Cloud도 Xcode 27).
- 서명 없이 빌드할 때 `CODE_SIGNING_ALLOWED=NO`를 쓰지 않는다 — App Group 엔타이틀먼트가 빠져 실행 직후 크래시한다. 대신 `CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=`.

## 개발 프로세스 (AI 개발 흐름)

**의도(이슈 TC) → 규칙 안에서 구현 → TC에서 테스트 도출 → 증거 → PR.** 사람 리뷰어는 diff 전체가 아니라 의도·경계·증거만 본다.

| 문서 | 내용 |
|---|---|
| [docs/process/planning.md](docs/process/planning.md) | AI 기획 추천(매일) → `approved` 승인 → 자동 개발(매일) → 출시 2주 뒤 사용량(매주). 서버 저장 기준, 트래킹 이벤트 형식 |
| [docs/process/pr-process.md](docs/process/pr-process.md) | 전체 흐름 한 장 요약, 위험도(경량/풀코스), "PR 만들어줘" 시 Claude가 하는 일 |
| [docs/process/tech-spec-process.md](docs/process/tech-spec-process.md) | GitHub Issue = 테크스펙(요약·요구사항·TC). 이슈 번호가 티켓 키 (`GH-12`) |
| [docs/process/testing.md](docs/process/testing.md) | 테스트 3계층(유닛/자동화/수동), 네이밍 `test_GH{n}_TC{m}_{조건}_{기대결과}()`, 목 규칙 |
| [docs/process/e2e-and-manual-tests.md](docs/process/e2e-and-manual-tests.md) | 자동화/수동 분류, UI 변경 공통 체크, 영역별(위젯·마이그레이션·알림) 체크 |
| [docs/process/verification-change.md](docs/process/verification-change.md) | `verification-change`·`baseline-change`·`schema-change` 라벨 |
| [docs/architecture/RULES.md](docs/architecture/RULES.md) | 아키텍처 규칙 R1~R9 (규칙/이유/예시/강제 수단/예외) |

작업 시 지킬 것:
- **브랜치**: `feature/GH-{이슈}-{설명}` (develop 기반). 브랜치명에서 이슈 번호를 읽어 `gh issue view`로 요구사항·TC를 확인하고 시작한다.
- **TC가 먼저다.** 이슈에 없는 케이스를 테스트로 만들려면 이슈에 TC를 먼저 추가한다(추가 전 사용자 확인). TC 번호는 이슈 안에서 유일하고 파일마다 1부터 다시 세지 않는다.
- **테스트 계층 배정은 승인받는다.** TC별로 유닛/자동화/수동 표를 먼저 보여주고, 승인 후 유닛 테스트 코드만 작성한다.
- **PR**: `.github/PULL_REQUEST_TEMPLATE.md`를 채워 `gh pr create --base develop`. 본문(위험도·커버리지 표·드리프트·설명이 필요한 결정)은 pr-process.md 절차대로 만들고, **생성 전에 본문을 보여주고 확인받는다.**
- 이슈 생성·수정, push, PR 생성은 외부에 보이는 작업이라 매번 확인받는다.
- **`approved` 라벨이 붙은 이슈**는 사람 승인이 끝난 것이다. `seep-run-approved` 스킬로 진행할 때는 브랜치·커밋·push·PR, 리뷰 준비 게이트(CI·TC 증거·독립 리뷰)까지 확인 없이 하고 보드 '리뷰'에서 멈춘다(작업자는 머지 안 함). 라벨이 붙으면 Orca Seep 봇이 작업자를 띄운다. develop 머지는 사람이 개발 빌드로 검수하고 "검수 끝"이라고 하면 Seep 봇이 한다. 사람이 정하는 건 승인·검수·출시(심사 요청) 시점이다. App Store 버전은 `releaseType` `AFTER_APPROVAL`로 제출해 심사 통과 즉시 자동 출시한다(수동 출시 단계 없음, planning.md 3-1).
- 프로젝트 스킬(`.claude/skills/`): `seep-idea-scout`(기획 추천), `seep-run-approved`(승인 기획 자동 개발), `seep-usage-report`(출시 후 사용량).
- 가슴속 3천원용 `3dollars:*` 플러그인 스킬(pr-body, test-cases, drift 등)은 지라·노션 전제라 이 레포에서 쓰지 않는다. 같은 단계를 위 문서대로 수행한다. 예외: `3dollars:simulator-test`는 레포의 `docs/process/testing.md`를 읽고 동작하므로 자동화 TC 실행에 쓴다.

## 아키텍처 규칙 요약

상세·예외는 [RULES.md](docs/architecture/RULES.md). 기존 위반은 `.swiftlint-baseline.json`에 동결, **새 위반만** 실패.

- **R1** 화면은 SwiftUI View + `@Observable` ViewModel. `import UIKit`·UIKit 래퍼(`UIViewRepresentable`·`UIHostingController`) 금지 (예외: `AppDelegate.swift`, 공유 확장 진입점 `share-extension/ShareViewController.swift`, 시스템 공유 시트 `AppShell/SystemShareSheet.swift`)
- **R2** `*ViewModel.swift`는 `import UIKit`·`import SwiftUI`·`UIApplication.shared` 금지(`Foundation`·`Observation`·필요하면 `Combine`). 의존은 `Dependency`로 주입, protocol 타입
- **R3** DB 접근(`AppDatabase.writer.read/write`·`db.execute`·이전용 `Realm()`)은 `seep-ios/Repository/`에서만. 위젯도 `WidgetWishRepository`·`WidgetCheckRepository`를 거친다 (예외: AppDelegate)
- **R4** `model/dto/` 레코드 저장 프로퍼티를 바꾸면 **`Repository/AppDatabase.swift`** `migrator`에 새 마이그레이션 추가. 동기화 대비로 UUID PK, 모든 테이블에 `updatedAt`·`deletedAt`(삭제는 표시만), PK 외 UNIQUE 금지
- **R5** 시트·풀스크린은 `.seepSheet(item:)`/`.seepFullScreenCover(item:)`로만(앱 잠금 오버레이·토스트·detent 보장). 탭 스택에 쌓는 화면은 내비게이션 바가 숨겨져 있어 뒤로 버튼을 직접 그린다
- **R6** 색은 `Color.gray5`·`.seepBlue`(`DesignSystem/SeepColor`), 폰트는 `Font.appleBold(size:)`(`SeepFont`), 문구는 `Text(Strings.xxx)`(리터럴 금지, 번역 안 하는 값은 `Text(verbatim:)`), 이미지는 `Assets.xxx`(`.swiftUIImage`). 넓은 화면 기둥은 `SeepLayout.maxContentWidth`
- **R7** 타입은 책임 하나. 타입 400·파일 600줄 초과는 `// swiftlint:disable:next type_body_length - {사유}`
- **R8** `print`·`try!`·`as!` 금지
- **R9** ViewModel 구조 Action/State/Route/Config/Dependency, View는 `send(_:)`로만 입력, `state` 하나를 읽고, `route`를 처리한 뒤 `send(.routeHandled)`
- **R10** 프로젝트 구성은 `project.yml`로만(`make project`), pbxproj 직접 수정 금지
- **R11** Firestore·Auth·Storage·Functions import는 `Repository/Sync/`·`Services/Account/`에서만. ViewModel은 `SyncEngineProtocol`·`AccountManagerProtocol`·`TogetherManagerProtocol`·`CheerManagerProtocol`만 의존 (GH-93, 설계 `docs/architecture/server-sync-design.md`)

## 로그 (트래킹 이벤트)

가슴속 3천원 iOS Log 모듈과 같은 형식이다 (`seep-ios/log/`).
- 이벤트: `ClickEvent`(GA `click`) / `ImpressionEvent`(`impression`) / `CustomEvent` — 공통 파라미터 `screen`, 클릭·노출은 `object_type`·`object_id`
- 전송: ViewModel `Dependency.logManager: LogManagerProtocol = LogManager.shared` → `sendEvent(event:)`. 화면명은 ViewModel의 `screenName`
- 페이지뷰: 화면에 `.trackScreen(.home)`(처음 나타날 때 한 번)
- 테스트: `seep-iosTests/Log/MockLogManager.swift`의 `sentEvents`로 단언
- 새 값은 snake_case로 `LogObjectId`·`ScreenName`·`EventName`·`ParameterName`에 추가

## 디렉터리 구조

```
seep-ios/
├── DesignSystem/             # 앱·위젯 공용 SwiftUI 토큰·컴포넌트 (SeepColor, SeepFont, DdayBadge, WishRow, CategoryTabs, SeepCTA …) — 동기화 폴더
├── AppShell/                 # 앱 SwiftUI 기반: AppRouter(탭·딥링크), ToastCenter, AppLockOverlay, SeepSheet, trackScreen — 동기화 폴더
├── Screens/{화면}/            # Home, Finished, Settings, Write, Detail, Search, Badge, YearReview, Place, SharePhoto — 동기화 폴더
│   ├── {Name}Screen.swift / {Name}View.swift   # SwiftUI
│   └── {Name}ViewModel.swift                    # @Observable (Action/State/Route/Config/Dependency)
├── Repository/               # AppDatabase(GRDB 스키마·App Group), WishRepository·WidgetWishRepository·WidgetCheckRepository(Protocol+Impl), WishRecordStore, LegacyRealm/(1회 이전) — DB 접근 지점
├── model/dto/                # GRDB 레코드 (WishRecord, WishStepRecord, WishSavingRecord, WishNotificationRecord) — 바꾸면 R4
├── model/presentation/       # 도메인 모델 (Wish, SeepNotification, HashtagType)
├── log/                      # LogManager(Firebase Analytics), ClickEvent·ImpressionEvent·CustomEvent, ScreenName …
├── Services/                 # 화면 아닌 기능: NotificationManager(로컬 알림), AuthenticationManager, CalendarManager, WishPhotoStorage, AppLock/·Place/·WishLink/
├── Support/                  # Preference(UserDefaults), DateUtils, AmountFormatter, WidgetCheckStore …
│   └── Extensions/           # Foundation 확장(Date·Bundle·Array …). 색·폰트 토큰은 DesignSystem/
├── Generated/                # SwiftGen 산출물 (Strings.swift, Assets.swift) — 직접 수정 금지
└── Resources/                # xcassets, Localization.xcstrings(원문 ko)·Localizable·AppShortcuts·InfoPlist 카탈로그, Firebase plist, Lottie
widget/                       # small-write / small-remain / medium-horizontal / medium-vertical 위젯
seep-iosTests/                # {ViewModel}Tests.swift, Mock/Mock{Protocol}.swift
├── Features/{화면}/          # 화면별 기능 테스트 (GH-64 R-44) — 동기화 폴더, ViewModelTestCase 상속
```

## 주요 개발 패턴

### ViewModel 구조 (R9)

```swift
import Foundation
import Observation

extension MyViewModel {
    enum Action {
        case onAppear
        case didTapFinish(Wish)
        case routeHandled
    }

    struct State: Equatable {
        var wishes: [Wish] = []
    }

    enum Route: Equatable {
        case wishDetail(id: String)
        case errorAlert(message: String)
    }

    struct Config {
        let category: Category
    }

    struct Dependency {
        let wishRepository: WishRepository
        let notificationManager: NotificationManagerProtocol
        let logManager: LogManagerProtocol

        init(
            wishRepository: WishRepository = WishRepositoryImpl(),
            notificationManager: NotificationManagerProtocol = NotificationManager.shared,
            logManager: LogManagerProtocol = LogManager.shared
        ) {
            self.wishRepository = wishRepository
            self.notificationManager = notificationManager
            self.logManager = logManager
        }
    }
}

@Observable
final class MyViewModel {
    let screenName: ScreenName = .home
    private(set) var state = State()
    private(set) var route: Route?
    private let config: Config
    private let dependency: Dependency

    init(config: Config, dependency: Dependency = Dependency()) {
        self.config = config
        self.dependency = dependency
    }

    func send(_ action: Action) {
        switch action {
        case .onAppear:
            state.wishes = dependency.wishRepository.fetchWishes(category: config.category, sort: .deadline, isOnlyFinished: false)
        case .didTapFinish(let wish):
            finishWish(wish)
        case .routeHandled:
            route = nil
        }
    }

    private func finishWish(_ wish: Wish) {
        switch dependency.wishRepository.finishWish(wish: wish) {
        case .success(let finished):
            dependency.notificationManager.cancelNotifications(wish: finished)
        case .failure(let error):
            route = .errorAlert(message: error.localizedDescription)
        }
    }
}
```

### View

```swift
import SwiftUI

struct MyView: View {
    @State var viewModel: MyViewModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        List(viewModel.state.wishes) { wish in
            Button {
                viewModel.send(.didTapFinish(wish))
            } label: {
                Text(verbatim: wish.title)
                    .font(.appleSemiBold(size: 16))
                    .foregroundStyle(Color.gray5)
            }
        }
        .onAppear { viewModel.send(.onAppear) }
        .trackScreen(viewModel.screenName)
        .onChange(of: viewModel.route) { _, route in
            handle(route)
        }
    }

    // MARK: Route
    private func handle(_ route: MyViewModel.Route?) {
        guard let route else { return }
        switch route {
        case .wishDetail(let id):
            router.wishPath.append(.wishDetail(id: id, isFinished: false))
        case .errorAlert:
            break // .alert 바인딩
        }
        viewModel.send(.routeHandled)
    }
}
```
- 시트는 `.seepSheet(item:)`로만 띄운다(R5). 토스트는 `@Environment(ToastCenter.self)`의 `show(_:)`.
- 테스트는 `seep-iosTests/Features/{화면}/{화면}FeatureTests.swift`에서 `ViewModelTestCase`를 상속해 `send` → `state`/`route`/`logManager` 로 단언한다.

### Repository (R3)

- Protocol + Impl 구조 (`WishRepository` / `WishRepositoryImpl`). 쓰기 결과는 `Result<_, RepositoryError>`로 돌려준다 (`try!` 금지, R8).
- 새 조회/쓰기는 `WishRepository`에 메서드를 추가하고, `seep-iosTests/Mock/MockWishRepository.swift`도 같이 맞춘다.
- 구현은 `WishRecordStore`(살아 있는 줄만 읽기, 쓰기 때 `updatedAt` 갱신, 삭제는 `deletedAt`)를 거친다. 저장소 테스트는 `AppDatabase.makeInMemory()`로 실제 구현을 돌리고 `snapshot()`으로 삭제 표시까지 확인한다 (`WishRepositoryTests`).

### UI

- SwiftUI. 공용 컴포넌트는 `DesignSystem/`(앱·위젯 공용이라 도메인 타입·`Strings`에 의존하지 않는다 — 문구는 인자로 받는다), 앱 기반은 `AppShell/`.
- 색·폰트·문자열·이미지는 토큰/SwiftGen만 (R6). 새 색은 `SeepColor`에 토큰부터, 새 문자열은 `Localization.xcstrings`에 키·comment 추가 → `make swiftgen`(GH-100). 날짜는 `DisplayDate`(로케일 템플릿), 문장 이어 붙이기 금지. 용어·어조는 `docs/i18n/TRANSLATION.md`.
- 넓은 화면은 콘텐츠를 `WideScreenLayout.maxContentWidth`(600) 기둥으로 가운데 둔다.

## 코드 스타일

- Import 순서: 표준 → 서드파티, 사이 한 줄.
- 파일 구성: Import → 선언 → Nested Types → Properties → Initializers → Public → Private → Extensions.
- 주석은 "왜"에 집중.
- 커밋 메시지: `GH-12 : {한 줄 설명}` (이슈 없으면 `NO-ISSUE : …`).

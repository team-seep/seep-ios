import Foundation

/// GA(Firebase Analytics)로 보내는 이벤트. 형식은 가슴속 3천원 iOS Log 모듈과 같다.
/// 모든 이벤트에는 `screen` 파라미터가 붙고, 클릭·노출은 `object_type` / `object_id` 로 대상을 구분한다.
protocol LogEventType {
    var screen: ScreenName { get set }
    var name: EventName { get set }
    var extraParameters: [ParameterName: Any]? { get set }
}

extension LogEventType {
    var parameters: [String: Any] {
        var result: [String: Any] = [:]

        if let extraParameters {
            extraParameters.forEach { key, value in
                if let objectId = value as? LogObjectId {
                    result[key.rawValue] = objectId.rawValue
                } else if let objectType = value as? LogObjectType {
                    result[key.rawValue] = objectType.rawValue
                } else {
                    result[key.rawValue] = value
                }
            }
        }

        result[ParameterName.screen.rawValue] = screen.rawValue
        return result
    }
}

struct ClickEvent: LogEventType {
    var screen: ScreenName
    var name: EventName = .click
    var extraParameters: [ParameterName: Any]?

    init(
        screen: ScreenName,
        objectType: LogObjectType,
        objectId: LogObjectId,
        extraParameters: [ParameterName: Any]? = nil
    ) {
        self.screen = screen

        var clickObject: [ParameterName: Any] = [
            .objectId: objectId,
            .objectType: objectType
        ]

        if let extraParameters {
            clickObject.merge(extraParameters) { _, new in new }
        }

        self.extraParameters = clickObject
    }
}

struct ImpressionEvent: LogEventType {
    var screen: ScreenName
    var name: EventName = .impression
    var extraParameters: [ParameterName: Any]?

    init(
        screen: ScreenName,
        objectType: LogObjectType,
        objectId: LogObjectId,
        extraParameters: [ParameterName: Any]? = nil
    ) {
        self.screen = screen

        var impressionObject: [ParameterName: Any] = [
            .objectId: objectId,
            .objectType: objectType
        ]

        if let extraParameters {
            impressionObject.merge(extraParameters) { _, new in new }
        }

        self.extraParameters = impressionObject
    }
}

struct CustomEvent: LogEventType {
    var screen: ScreenName
    var name: EventName
    var extraParameters: [ParameterName: Any]?

    init(
        screen: ScreenName,
        name: EventName,
        extraParameters: [ParameterName: Any]? = nil
    ) {
        self.screen = screen
        self.name = name
        self.extraParameters = extraParameters
    }
}

enum LogObjectType: String {
    case button
    case card
    case tab
    case banner
    case widget
    case notification
}

/// 클릭·노출 대상. 새 기능의 트래킹 이벤트는 여기에 케이스를 추가한다 (docs/process/planning.md "트래킹 이벤트").
enum LogObjectId: String {
    case write
    case wish
    case finish
    case delete
    case edit
    case share
    case sortOrder = "sort_order"
    case onlyFinished = "only_finished"
    case viewType = "view_type"
    case category
    case addStep = "add_step"
    case checkStep = "check_step"
    case addSaving = "add_saving"
    case saveSaving = "save_saving"
    /// 상세 "적금 계획" 줄 "＋ 계획 세우기"/"변경" (GH-121)
    case savingPlan = "saving_plan"
    /// 적금 계획 시트 "계획 세우기"(저장). 금액은 보내지 않는다 (GH-121)
    case saveSavingPlan = "save_saving_plan"
    /// 적금 계획 넣는 날 알림을 눌러 상세 진입 (GH-121)
    case savingPlanNotification = "saving_plan_notification"
    case finishNoteSheet = "finish_note_sheet"
    case saveFinishNote = "save_finish_note"
    /// 완료 소감 시트의 이룬 날 사진 칸 / 사진을 붙여 저장 · 상세 "담을 때 → 이룬 날" 섹션 (GH-153)
    case addFinishPhoto = "add_finish_photo"
    case saveFinishPhoto = "save_finish_photo"
    case finishPhotoPair = "finish_photo_pair"
    case skipFinishNote = "skip_finish_note"
    case addCalendar = "add_calendar"
    case confirmAddCalendar = "confirm_add_calendar"
    /// 홈 필터 바 달력 버튼 (GH-207)
    case openWishCalendar = "open_wish_calendar"
    /// 싶 달력 고르기 시트 "n월 n일로 정하기" 저장 성공 (GH-207)
    case scheduleWishOnDay = "schedule_wish_on_day"
    /// 싶 달력에서 날짜가 들어간 작성 화면 열기 (GH-207)
    case writeWishOnDay = "write_wish_on_day"
    case search
    case searchResult = "search_result"
    case searchEmpty = "search_empty"
    case yearReviewBanner = "year_review_banner"
    case closeYearReviewBanner = "close_year_review_banner"
    case shareYearReview = "share_year_review"
    case badgeCollection = "badge_collection"
    case newBadge = "new_badge"
    case viewBadges = "view_badges"
    case pinWish = "pin_wish"
    case unpinWish = "unpin_wish"
    case pinLimitToast = "pin_limit_toast"
    case wishLink = "wish_link"
    case wishLinkPreview = "wish_link_preview"
    case pasteWishLink = "paste_wish_link"
    case sleepingWishCard = "sleeping_wish_card"
    case keepSleepingWish = "keep_sleeping_wish"
    case releaseSleepingWish = "release_sleeping_wish"
    /// 보내주기 시트 "보내주기" (+reason: 칩 키 또는 none, has_note) (GH-132)
    case letGoWish = "let_go_wish"
    /// 보내준 싶 다시 꺼내기 — 메뉴·길게 누르기·토스트 "되돌리기" (GH-132)
    case restoreLetGoWish = "restore_let_go_wish"
    /// 이룬 싶 탭 [이룬 싶 | 보내준 싶] 전환에서 "보내준 싶" (GH-132)
    case letGoList = "let_go_list"
    case addPlace = "add_place"
    /// 상세 장소 섹션 "근처에 가면 알려줘요" 토글 (+enabled: 켜려는 값) (GH-126)
    case nearbyAlert = "nearby_alert"
    /// 근처 알림 10개 한도 토스트 노출 (GH-126)
    case nearbyAlertLimitToast = "nearby_alert_limit_toast"
    case selectPlace = "select_place"
    case placeMap = "place_map"
    case placeMapWish = "place_map_wish"
    case addPhoto = "add_photo"
    /// 적기·수정 문서 "사진에서 찾았어요" 칩 줄 노출 (+title_count, has_amount) (GH-144)
    case photoTextSuggestion = "photo_text_suggestion"
    /// 사진에서 찾은 제목·금액 칩 탭 (+kind: title·amount) (GH-144)
    case fillFromPhotoText = "fill_from_photo_text"
    /// 적기 문서 "캡처 여러 장으로 한 번에 담기" (GH-183)
    case captureBatchEntry = "capture_batch_entry"
    /// 캡처 확인 시트 "n개 담기" (GH-183)
    case saveCaptureBatch = "save_capture_batch"
    case changePhoto = "change_photo"
    case deletePhoto = "delete_photo"
    /// 문서·사진 편집 시트 "사진 더하기"·"＋" 타일로 사진을 붙임(+count 붙은 장수) · 상세 사진을 눌러 크게 보기(+count 사진 수) ·
    /// 사진 2장 이상인 싶 상세가 열림 (GH-206)
    case addMorePhotos = "add_more_photos"
    case openPhotoViewer = "open_photo_viewer"
    case photoAlbum = "photo_album"
    case controlWrite = "control_write"
    case shortcutWrite = "shortcut_write"
    case widgetCheckStep = "widget_check_step"
    case widgetFinishWish = "widget_finish_wish"
    case widgetUnfinishWish = "widget_unfinish_wish"
    case lockscreenDdayWidget = "lockscreen_dday_widget"
    case lockscreenRemainWidget = "lockscreen_remain_widget"
    case appLock = "app_lock"
    case enableAppLock = "enable_app_lock"
    case disableAppLock = "disable_app_lock"
    case unlockApp = "unlock_app"
    // GH-64 메인 탭 · 적기 시트
    case tabWish = "tab_wish"
    case tabFinished = "tab_finished"
    case tabWrite = "tab_write"
    case tabSettings = "tab_settings"
    case writeCategory = "write_category"
    case finishedTabDot = "finished_tab_dot"
    // GH-64 이룬 싶·설정
    case yearReviewCard = "year_review_card"
    /// 이룬 싶 탭 "싶에 다가간 날" 잔디 카드 노출 · 칸(+count) · 그날 시트의 줄 (GH-146)
    case activityGrass = "activity_grass"
    case activityDay = "activity_day"
    case activityDayWish = "activity_day_wish"
    /// 완료 소감 시트 기대 비교 세 칸 중 하나를 고름 (+expectation: worse·same·better) (GH-139)
    case selectExpectation = "select_expectation"
    /// 이룬 싶 탭 "기대보다 좋았어요" 요약 카드 노출 · "모아 보기" (GH-139)
    case expectationSummary = "expectation_summary"
    case expectationBetterFilter = "expectation_better_filter"
    /// 이룬 싶 탭 "1년 전 오늘 이룬 싶" 카드 노출(+count) · 줄(+years_ago) (GH-131)
    case onThisDayCard = "on_this_day_card"
    case onThisDayWish = "on_this_day_wish"
    /// 설정 "그날의 싶 알림" 스위치 (+is_on) (GH-131 R-8)
    case onThisDayNotificationSetting = "on_this_day_notification_setting"
    /// "n년 전 오늘" 알림을 눌러 상세가 열림 (GH-131)
    case onThisDayNotification = "on_this_day_notification"
    case notificationSetting = "notification_setting"
    case viewTypeSetting = "view_type_setting"
    /// 설정 "화면 모드"에서 고름 (+type) (GH-85)
    case selectAppearance = "select_appearance"
    /// 설정 "시작 카테고리"에서 고름 (+type) (GH-86)
    case selectStartCategory = "select_start_category"
    /// 설정 "언어" → iOS 앱 설정 (GH-103 R-9)
    case language = "language"
    case selectLanguage = "select_language"
    /// 홈 "선택" → 선택 모드 (GH-86)
    case selectWishes = "select_wishes"
    /// 홈 태그 필터 칩 (GH-136)
    case tagFilter = "tag_filter"
    /// 홈 "하는 중" 칩 (GH-143)
    case inProgressFilter = "in_progress_filter"
    /// 홈 셀의 다음 단계 칩 (+category) (GH-142)
    case checkNextStep = "check_next_step"
    /// 상세 상태 줄 "시작했어요" (GH-143)
    case startWish = "start_wish"
    /// 상세 상태 줄·자동 시작 토스트 "되돌리기" (GH-143)
    case unstartWish = "unstart_wish"
    /// 단계 체크·저금 기록으로 자동 시작해 토스트가 뜸 (+trigger: step·saving) (GH-143)
    case autoStartWish = "auto_start_wish"
    /// 선택 모드 일괄 삭제 확인 (+count) (GH-86)
    case deleteSelectedWishes = "delete_selected_wishes"
    /// 선택 모드 "n개 보내기" (+count, +category) (GH-125)
    case shareSelectedWishes = "share_selected_wishes"
    /// 골라서 보내기 미리보기 "보내기" (+count, +type: dday_link·dday·link·none) (GH-125)
    case sendWishList = "send_wish_list"
    case widgetGuide = "widget_guide"
    case controlGuide = "control_guide"
    case rateApp = "rate_app"
    case contact = "contact"
    case license = "license"
    /// 개인정보 처리방침 링크 (+type: account_card·info) (GH-145)
    case privacyPolicy = "privacy_policy"
    case detailEdit = "detail_edit"
    case detailMore = "detail_more"
    /// 작성·수정 문서 더하기 칩 (GH-70)
    case addBlock = "add_block"
    case discardWrite = "discard_write"
    /// 상세 "미래의 나에게" ＋ 쓰기·다시 쓰기 (GH-61)
    case writeFutureLetter = "write_future_letter"
    /// 편지 시트 봉인하기 (GH-61)
    case sealFutureLetter = "seal_future_letter"
    /// 완료 순간 열린 편지 카드 노출 (GH-61)
    case futureLetter = "future_letter"
    /// 이어서 적기 (소감 시트·이룬 싶 상세 ⋯) (GH-84)
    case chainNextWish = "chain_next_wish"
    /// 이어서 연 작성 화면에서 저장 (GH-84)
    case saveChainedWish = "save_chained_wish"
    /// 상세 "이어지는 싶" 섹션에서 다른 싶 줄 (GH-84)
    case chainWishRow = "chain_wish_row"
    /// 필터 바 "순서 바꾸기" (GH-73)
    case reorderWishes = "reorder_wishes"
    /// 순서 바꾸기 모드에서 위시를 옮겨 놓음 (GH-73)
    case moveWish = "move_wish"
    /// 홈 "예전 위시를 불러오지 못했어요" 카드 노출 (GH-96)
    case migrationNotice = "migration_notice"
    /// 이전 실패 카드 [다시 시도] (GH-96)
    case migrationRetry = "migration_retry"
    /// 이전 실패 카드 [문의하기] (GH-96)
    case migrationContact = "migration_contact"
    /// 상세 일지 "＋ 남기기"·"＋ 오늘 한 줄 남기기" (GH-95)
    case addJournal = "add_journal"
    /// 일지 시트 "남기기" 저장 성공 (GH-95)
    case saveJournal = "save_journal"
    /// 상세 일지 "모두 보기" (GH-95)
    case viewAllJournals = "view_all_journals"
    /// 아이패드 사이드바 항목 (+type: category·finished·badge·map·settings) (GH-99)
    case sidebarItem = "sidebar_item"
    /// 아이패드 레이아웃으로 처음 보일 때 (+type: three_column·two_column) (GH-99)
    case padLayout = "pad_layout"
    /// 마이 탭 비회원 카드 "Apple로 계속하기" (GH-93)
    case accountSignIn = "account_sign_in"
    /// 마이 탭 회원 카드 → 계정 화면 (GH-93)
    case accountCard = "account_card"
    /// 계정 화면 "지금 동기화" (GH-93)
    case syncNow = "sync_now"
    /// 계정 화면 "로그아웃" (GH-93)
    case logout = "logout"
    /// 계정 화면 "계정 삭제" (GH-93)
    case deleteAccount = "delete_account"
    /// 홈 갖고 싶어요 "다 합치면" 카드 노출 (+count) (GH-148)
    case wishTotalSummary = "wish_total_summary"
    /// "다 합치면" 카드 펼치기 (GH-148)
    case expandWishTotal = "expand_wish_total"
    /// 펼친 "다 합치면" 카드의 싶 한 줄 → 상세 (GH-148)
    case wishTotalItem = "wish_total_item"
    /// 홈 "담은 지 n년" 경과 뱃지가 1개 이상 보임, 화면 진입당 1회 (+count) (GH-133)
    case waitingSinceBadge = "waiting_since_badge"
    /// 경과 뱃지가 달린 싶 → 상세 (GH-133)
    case waitingSinceWish = "waiting_since_wish"
    /// 작성·수정 언제까지 시트 항목 (+type: date·month·year·next_year·none) (GH-118)
    case selectDeadlineKind = "select_deadline_kind"
    /// 상세 기간 지난 카드 노출 (GH-118)
    case deadlineOverCard = "deadline_over_card"
    /// 상세 기간 지난 카드 "미루기" (+type: month·year·next_year) (GH-118)
    case postponeDeadline = "postpone_deadline"
    /// 상세 기간 지난 카드 "기한 없애기" (+type) (GH-118)
    case clearDeadline = "clear_deadline"
    /// "누구랑" 시트 "정했어요" (+count: 고른 인원 수) (GH-122)
    case companionSave = "companion_save"
    /// 상세 "누구랑" 사람 칩 → 사람별 모아보기 (GH-122)
    case companionChip = "companion_chip"
    /// 예산 블록 "＋ 항목 추가" (+category) (GH-181)
    case addBudgetItem = "add_budget_item"
    /// 상세 예산 섹션 "변경" (GH-181)
    case editBudget = "edit_budget"
    /// 사람별 모아보기 "공유" (GH-122)
    case companionShare = "companion_share"
    /// 홈 새해 챌린지 카드 노출·탭 (GH-166)
    case newyearChallengeCard = "newyear_challenge_card"
    /// 홈 새해 챌린지 카드 X (GH-166)
    case closeNewyearChallengeCard = "close_newyear_challenge_card"
    /// 새해 챌린지 예시 "담기" (+category) (GH-166)
    case addChallengeTemplate = "add_challenge_template"
    /// 새해 챌린지 "직접 적기" (GH-166)
    case writeChallengeWish = "write_challenge_wish"
    /// 새해 챌린지 완료 화면 "공유하기" (GH-166), 챌린지 화면(다 채운 상태) "공유하기" (GH-178 R-10)
    case shareNewyearChallenge = "share_newyear_challenge"
    /// 완료·공유 화면 "위시 고치기" (GH-178 R-10)
    case editNewyearChallengeWishes = "edit_newyear_challenge_wishes"
    /// App Store 인앱 이벤트 딥링크로 열림 (GH-166)
    case newyearChallengeEvent = "newyear_challenge_event"
    /// 상세 "가는 김에" 섹션 노출 (+count) (GH-134)
    case nearbyWishes = "nearby_wishes"
    /// "가는 김에" 캐러셀의 위시 카드 → 상세 (GH-134)
    case nearbyWishCard = "nearby_wish_card"
    /// "가는 김에" "지도에서 보기" (GH-134)
    case nearbyWishMap = "nearby_wish_map"
    /// 새해 챌린지 "내가 담은 위시"의 위시 → 상세 (+category) (GH-178)
    case challengeMyWish = "challenge_my_wish"
    /// 새해 챌린지 서브탭 "내가 담은 위시"·"추천 위시" (+type=my_wishes/recommended) (GH-178 R-13)
    case newyearChallengeTab = "newyear_challenge_tab"
    /// "내가 담은 위시" 탭 "편집" (GH-178 R-14)
    case editChallengeWishes = "edit_challenge_wishes"
    /// 편집 모드 "챌린지에서 빼기" (+count) (GH-178 R-14)
    case removeChallengeWishes = "remove_challenge_wishes"
    /// 편집 모드 "삭제" 확인 (+count) (GH-178 R-14)
    case deleteChallengeWishes = "delete_challenge_wishes"
    /// 이룬 싶 탭 '다녀온 곳' 카드 → 도장첩 (GH-170)
    case visitedStamps = "visited_stamps"
    /// 도장첩 도장 → 위시 상세 (GH-170)
    case visitedStamp = "visited_stamp"
    /// 도장첩 '지도로 보기' (GH-170)
    case visitedMap = "visited_map"
    /// 장소 지도 필터 '가고 싶은 곳'·'다녀온 곳' (+type=want/visited) (GH-170 R-8)
    case placeMapFilter = "place_map_filter"
    /// "기존 위시에서 가져오기" (GH-178 R-15)
    case importChallengeWishes = "import_challenge_wishes"
    /// 가져오기 화면 "담기" (+count) (GH-178 R-15)
    case confirmImportChallengeWishes = "confirm_import_challenge_wishes"
    /// 공유 확장 시트가 뜸 (+content_type) (GH-130)
    case shareSheet = "share_sheet"
    /// 공유 확장 "담기" 저장 성공 (+category) (GH-130)
    case shareSave = "share_save"
    /// 공유 확장 "취소" (GH-130)
    case shareCancel = "share_cancel"
    /// 초대 시트 '초대 링크 보내기' (GH-201)
    case inviteTogether = "invite_together"
    /// 수락 화면 '같이 할래요' (GH-201)
    case acceptTogether = "accept_together"
    /// '그만 같이 하기' 확인 (GH-201)
    case leaveTogether = "leave_together"
    /// 이룬 싶 상세 "엔딩 크레딧 보기" 줄(wish_detail) · 소감 저장 뒤 토스트 "보기"(home) (GH-212)
    case openEndingCredits = "open_ending_credits"
    /// 엔딩 크레딧을 마지막 장면까지 봄. 열 때마다 한 번 (GH-212)
    case endingCreditsEnd = "ending_credits_end"
    /// 완성된 엔딩 크레딧 영상으로 공유 시트를 엶 (GH-212)
    case shareEndingCredits = "share_ending_credits"
}

import Foundation

struct ScreenName: RawRepresentable, Hashable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }
}

extension ScreenName {
    static let empty = ScreenName(rawValue: "empty")

    static let splash = ScreenName(rawValue: "splash")
    /// 화면과 무관하게 앱 실행 때 보내는 이벤트 (GH-79 db_migration)
    static let appLaunch = ScreenName(rawValue: "app_launch")
    static let home = ScreenName(rawValue: "home")
    static let sortOrderBottomSheet = ScreenName(rawValue: "sort_order_bottom_sheet")
    static let finishNoteBottomSheet = ScreenName(rawValue: "finish_note_bottom_sheet")
    static let futureLetterBottomSheet = ScreenName(rawValue: "future_letter_bottom_sheet")
    static let write = ScreenName(rawValue: "write")
    static let wishDetail = ScreenName(rawValue: "wish_detail")
    static let wishEdit = ScreenName(rawValue: "wish_edit")
    static let finished = ScreenName(rawValue: "finished")
    static let notification = ScreenName(rawValue: "notification")
    static let sharePhoto = ScreenName(rawValue: "share_photo")
    /// 골라서 보내기 미리보기 (GH-125)
    static let shareWishList = ScreenName(rawValue: "share_wish_list")
    static let wishSearch = ScreenName(rawValue: "wish_search")
    static let yearReview = ScreenName(rawValue: "year_review")
    static let yearReviewList = ScreenName(rawValue: "year_review_list")
    static let badgeBottomSheet = ScreenName(rawValue: "badge_bottom_sheet")
    static let badgeCollection = ScreenName(rawValue: "badge_collection")
    static let placeSearchBottomSheet = ScreenName(rawValue: "place_search_bottom_sheet")
    static let placeMap = ScreenName(rawValue: "place_map")
    /// 다녀온 곳 도장첩 (GH-170)
    static let visitedStamps = ScreenName(rawValue: "visited_stamps")
    static let writeControl = ScreenName(rawValue: "write_control")
    static let checkWidget = ScreenName(rawValue: "check_widget")
    static let lockScreenWidget = ScreenName(rawValue: "lock_screen_widget")
    static let appLockBottomSheet = ScreenName(rawValue: "app_lock_bottom_sheet")
    static let appLock = ScreenName(rawValue: "app_lock")
    static let writeCategorySheet = ScreenName(rawValue: "write_category_sheet")
    static let settings = ScreenName(rawValue: "settings")
    /// 마이 탭 > 계정 화면 (GH-93)
    static let account = ScreenName(rawValue: "account")
    /// 화면과 무관한 동기화 이벤트 (GH-93 sync_push·sync_pull·sync_error)
    static let sync = ScreenName(rawValue: "sync")
    static let widgetGuide = ScreenName(rawValue: "widget_guide")
    static let controlGuide = ScreenName(rawValue: "control_guide")
    static let license = ScreenName(rawValue: "license")
    /// 상세 일지 한 줄 남기기 시트 (GH-95)
    static let journalBottomSheet = ScreenName(rawValue: "journal_bottom_sheet")
    /// 작성·수정 문서 "누구랑 하고 싶어요?" 시트 (GH-122)
    static let companionBottomSheet = ScreenName(rawValue: "companion_bottom_sheet")
    /// 사람별 모아보기 (GH-122)
    static let companionWishes = ScreenName(rawValue: "companion_wishes")
    /// 새해 챌린지 화면 (GH-166)
    static let newyearChallenge = ScreenName(rawValue: "newyear_challenge")
    /// 새해 챌린지 완료·공유 화면 (GH-166)
    static let newyearChallengeComplete = ScreenName(rawValue: "newyear_challenge_complete")
    /// 새해 챌린지 "기존 위시에서 가져오기" 시트 (GH-178 R-15)
    static let newyearChallengeImport = ScreenName(rawValue: "newyear_challenge_import")
    /// App Store 인앱 이벤트 딥링크로 열림 (GH-166)
    static let appStoreEvent = ScreenName(rawValue: "app_store_event")
    /// 공유 시트 "싶에 담기" 확장 (GH-130)
    static let shareExtension = ScreenName(rawValue: "share_extension")
}

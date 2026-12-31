import Foundation

enum EventName: String {
    case click = "click"
    case impression = "impression"
    case savePhoto = "save_photo"
    /// Realm → GRDB 1회 이전 결과 (GH-79 R-22)
    case dbMigration = "db_migration"
    /// Apple 로그인(=가입) 성공 (GH-93 R-46)
    case accountSignIn = "account_sign_in"
    /// 로그아웃 (+type: keep·erase) (GH-93)
    case accountSignOut = "account_sign_out"
    /// 계정 삭제 완료 (GH-93)
    case accountDelete = "account_delete"
    /// 동기화 올리기 한 번 (+count, photo_count, trigger) (GH-93)
    case syncPush = "sync_push"
    /// 동기화 받기 한 번 (+count, photo_count, purge_count, is_full_pull, trigger) (GH-93)
    case syncPull = "sync_pull"
    /// 동기화 실패 (+error_type: sign_in·push·pull·photo_upload·photo_download) (GH-93)
    case syncError = "sync_error"
    /// 근처 알림(`nearby-{wishId}`)을 눌러 앱이 열림 (GH-126)
    case openNearbyAlert = "open_nearby_alert"
    /// 새해 챌린지 목표 도달 (+count). 기기·챌린지당 1회 (GH-166)
    case newyearChallengeComplete = "newyear_challenge_complete"
    /// 상세 "가는 김에" 캐러셀을 처음 옆으로 넘김 (상세가 나타날 때마다 1번) (GH-134)
    case nearbyWishesScroll = "nearby_wishes_scroll"
    /// 기기 안 AI 가 사진 한 장을 다 알아봤다 (+result, duration_ms, has_price) (GH-197)
    case photoAiAnalyze = "photo_ai_analyze"
    /// 같이 하는 단계를 체크함. 풀 때·혼자 싶은 보내지 않는다 (GH-201)
    case togetherStepChecked = "together_step_checked"
    /// 사진 위젯을 둔 기기에서 앱을 켬. 하루 1번 (+count: 위젯 수) (GH-216)
    case photoWidgetInstalled = "photo_widget_installed"
}

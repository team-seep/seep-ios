import Foundation

/// 로그 전송 창구. Firebase 를 모르는 파일로 따로 둬서, Firebase 를 띄우지 않는 공유 확장(GH-130)도
/// 같은 이벤트 타입으로 기록하고(`PendingLogQueue`) 앱이 `LogManager`로 대신 보낸다
protocol LogManagerProtocol {
    func sendPageView(screen: ScreenName, type: AnyObject.Type)

    func sendPageView(screen: ScreenName, type: AnyObject.Type, extraParameters: [ParameterName: Any]?)

    func sendEvent(event: LogEventType)
}

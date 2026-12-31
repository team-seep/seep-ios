import Foundation

extension TogetherError {
    /// 토스트·시트에 보일 말. 초대를 여는 화면은 상태별 화면(`TogetherInviteViewModel.Phase`)을 쓴다
    var message: String {
        switch self {
        case .offline: return Strings.Together.Error.offline
        case .notSignedIn: return Strings.Together.Row.signIn
        case .notFound, .expired, .used: return Strings.Together.Accept.invalid
        case .full: return Strings.Together.Accept.full
        case .ownInvite: return Strings.Together.Accept.own
        case .invalidName: return Strings.Together.Error.name
        case .forbiddenWord: return Strings.Together.Error.forbiddenText
        case .failed: return Strings.Together.Error.failed
        }
    }

    init(_ error: Error) {
        self = error as? TogetherError ?? .failed
    }
}

/// 상대 이름을 화면 글로 바꾼다
enum TogetherName {
    /// 이름을 못 받았으면 "상대"
    static func display(_ name: String) -> String {
        name.isEmpty ? Strings.Together.partner : name
    }

    /// "지은과 같이 이루는 중" / "민수와 같이 이루는 중". 이룬 싶이면 "지은과 같이 이룬 싶" (GH-223 R-5)
    static func chip(_ name: String, isFinished: Bool = false) -> String {
        let name = display(name)
        if isFinished {
            return WishCompanion.hasFinalConsonant(name)
                ? Strings.Together.Detail.doneChipFormat(name)
                : Strings.Together.Detail.doneChipVowelFormat(name)
        }
        return WishCompanion.hasFinalConsonant(name)
            ? Strings.Together.Detail.chipFormat(name)
            : Strings.Together.Detail.chipVowelFormat(name)
    }
}

/// 신고 메일 (GH-201 신고·차단 2). 어느 사본인지 운영자가 찾을 수 있게 id 를 본문에 넣는다
enum TogetherReport {
    static func mailURL(sharedWishId: String, email: String?, deviceInfo: DeviceInfo) -> URL? {
        SettingsLinks.contactMailURL(
            email: email,
            appVersion: deviceInfo.appVersion,
            osVersion: deviceInfo.osVersion,
            deviceModel: deviceInfo.deviceModel,
            extraLine: Strings.Together.Report.lineFormat(sharedWishId)
        )
    }
}

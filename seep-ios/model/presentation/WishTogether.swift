import Foundation

/// 같이 이루는 싶의 상태 (GH-201). nil 이면 혼자 싶이다.
/// 로그인한 기기에 공유 사본(`sharedWish`)이 있을 때만 생긴다 — 로그아웃하면 혼자 싶으로 보인다
struct WishTogether: Hashable {
    enum Status: Hashable {
        /// 초대 링크를 보냈고 아직 아무도 들어오지 않았다
        case inviting
        case together(partnerName: String)
        /// 상대가 그만 같이 하기로 했다. 이름을 모르면(다른 기기에서 받은 경우) nil
        case partnerLeft(name: String?)
    }

    let sharedWishId: String
    let status: Status
    /// 상대가 먼저 이뤘다고 했다
    var isFinishedByPartner = false
    /// 이룬 뒤 둘이 남긴 한마디 (GH-223)
    var notes = TogetherNotes()

    /// 상대가 들어와 있다. 초대 중이거나 상대가 나갔으면 아니다
    var isWithPartner: Bool { partnerName != nil }

    /// 단계·제목이 상대에게 보이는(보일) 상태. 상대가 나간 뒤에는 아니다
    var isSharing: Bool {
        if case .partnerLeft = status { return false }
        return true
    }

    var partnerName: String? {
        if case .together(let name) = status { return name }
        return nil
    }
}

/// 둘의 한마디 (GH-223). 둘 다 남겨야 상대 글이 열린다
struct TogetherNotes: Hashable {
    enum Partner: Hashable {
        case none
        /// 남겼지만 글은 아직 이 기기에 없다
        case locked
        case opened(String)
    }

    /// 내가 남긴 글. nil 이면 안 남김
    var mine: String?
    var partner: Partner = .none
}

/// 같이 하는 단계를 체크한 사람
enum WishStepChecker: Hashable {
    case me
    case partner(name: String)
}

/// 상대에게 보이는 글의 규칙 (GH-201 신고·차단 1): 길이 제한과 금칙어.
/// 길이는 UTF-16 으로 센다 — 서버 규칙·함수가 세는 방식보다 늘 엄격해, 앱을 지난 글이 서버에서 막히지 않는다
enum TogetherText {
    static let nameMaxLength = 10
    static let titleMaxLength = 40
    static let emojiMaxLength = 16
    /// 한마디 입력은 40자(글자 수)까지다. 이모지는 한 글자가 여러 UTF-16 이라 넉넉히 둔다. 규칙의 제한과 같다 (GH-223)
    static let noteMaxLength = 400

    static func clipped(_ text: String, to limit: Int) -> String {
        guard text.utf16.count > limit else { return text }
        var result = ""
        var length = 0
        for character in text {
            length += character.utf16.count
            if length > limit { break }
            result.append(character)
        }
        return result
    }

    static func title(_ text: String) -> String {
        clipped(text, to: titleMaxLength)
    }

    /// 이모지는 잘라 쓰면 다른 그림이 되므로 넘치면 비운다
    static func emoji(_ text: String) -> String {
        text.utf16.count > emojiMaxLength ? "" : text
    }

    /// 앞뒤 공백을 지운 한마디. 비었으면 nil
    static func cleanedNote(_ text: String) -> String? {
        let note = clipped(text.trimmingCharacters(in: .whitespacesAndNewlines), to: noteMaxLength)
        return note.isEmpty ? nil : note
    }

    /// 앞뒤 공백을 지운 이름. 비었으면 nil
    static func cleanedName(_ text: String) -> String? {
        let name = clipped(text.trimmingCharacters(in: .whitespacesAndNewlines), to: nameMaxLength)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// 낱말마다 본다. 띄어쓰기를 지우고 이어 보면 "도시 발견", "질병 신고", "건강 간식"처럼 멀쩡한 단계가 막힌다
    static func hasForbiddenWord(_ text: String) -> Bool {
        text.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .contains { word in
                forbiddenWords.contains(String(word))
                    || forbiddenPhrases.contains(where: word.contains)
                    || (forbiddenPrefixes.contains(where: word.hasPrefix) && !allowedPrefixes.contains(where: word.hasPrefix))
            }
    }

    private static let forbiddenPhrases = [
        "씨발", "씨팔", "ㅅㅂ", "ㅆㅂ", "ㅂㅅ", "ㅈㄹ", "개새끼", "개색기", "개시발", "개병신", "좆", "존나", "지랄",
        "미친년", "미친놈", "썅", "니애미", "느금마", "걸레년", "섹스", "죽여버"
    ]
    /// 낱말 앞에 올 때만 욕인 것. 가운데에 오면 다른 말이다(질병신고, 건강간식)
    private static let forbiddenPrefixes = ["시발", "병신", "강간", "창녀"]
    private static let allowedPrefixes = ["시발점", "시발역"]
    private static let forbiddenWords: Set<String> = [
        "fuck", "fucker", "fucking", "motherfucker", "shit", "bitch", "bastard", "asshole", "cunt", "whore", "slut", "nigger", "faggot", "rape"
    ]
}

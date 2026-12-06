import Foundation

/// 공유 시트로 받은 것 (GH-130 R-1, R-3). 확장 진입점이 첨부에서 꺼낸 URL·글자를 이 타입 하나로 정리한다.
/// 분류 규칙만 있고 네트워크·UI 를 모른다(유닛 테스트 대상)
struct SharedContent: Equatable {
    enum Kind: String, Equatable {
        /// http/https 링크 → 갖고 싶어요
        case link
        /// 지도 앱 공유 링크 → 가고 싶어요
        case map
        /// 링크 없는 글자 → 하고 싶어요
        case text
    }

    let kind: Kind
    /// http/https 링크. 글자만 받았으면 nil
    let link: String?
    /// 링크를 뺀 글자의 첫 줄(지도 앱의 "[네이버 지도]" 같은 머리말 제외). 메타데이터 제목이 없을 때 제목으로 쓴다 (R-4)
    let textTitle: String
    /// 지도 링크에서 읽은 장소 단서(이름·주소·좌표). 지도가 아니거나 단서가 하나도 없으면 nil
    let placeQuery: MapPlaceQuery?

    /// 카테고리 기본값 (R-3)
    var defaultCategory: Category {
        switch kind {
        case .link: return .wantToGet
        case .map: return .wantToGo
        case .text: return .wantToDo
        }
    }

    /// 지도 앱 공유 링크의 호스트 (R-3). 짧은 링크 호스트(naver.me·kko.to)는 다른 공유에도 쓰여 지도 머리말이 같이 올 때만 지도로 본다
    private static let mapHosts: Set<String> = [
        "maps.apple.com", "maps.apple",
        "map.naver.com", "m.map.naver.com", "m.place.naver.com", "pcmap.place.naver.com",
        "map.kakao.com", "m.map.kakao.com", "place.map.kakao.com"
    ]
    private static let shortMapHosts: Set<String> = ["naver.me", "kko.to"]
    private static let mapHeaderMarkers = ["네이버 지도", "네이버지도", "naver map", "카카오맵", "카카오 맵", "kakaomap", "kakao map"]

    /// 첨부에서 꺼낸 URL·글자로 만든다. URL 이 없으면 글자 안의 첫 http/https 링크를 쓴다
    init(urls: [URL], texts: [String]) {
        // 같은 글자를 본문(attributedContentText)과 첨부로 두 번 주는 앱이 있어 겹친 것은 한 번만 쓴다
        var seen: Set<String> = []
        let text = texts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .joined(separator: "\n")
        let url = urls.first(where: Self.isWebURL) ?? Self.firstWebURL(in: text)
        let link = url.map { WishLinkInput(text: $0.absoluteString).link ?? $0.absoluteString }
        let lines = Self.contentLines(of: text)

        self.link = link
        self.textTitle = lines.first ?? ""
        if let url, Self.isMapLink(url, text: text) {
            self.kind = .map
            let query = Self.placeQuery(url: url, lines: lines)
            self.placeQuery = query.isEmpty ? nil : query
        } else {
            self.kind = url == nil ? .text : .link
            self.placeQuery = nil
        }
    }

    // MARK: - 분류

    private static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    private static func firstWebURL(in text: String) -> URL? {
        guard !text.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range)
            .compactMap(\.url)
            .first(where: isWebURL)
    }

    private static func isMapLink(_ url: URL, text: String) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let bareHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        if mapHosts.contains(bareHost) { return true }
        // maps.google.com 같은 다른 지도는 기획 범위 밖이라 일반 링크로 둔다
        guard shortMapHosts.contains(bareHost) else { return false }
        let lowered = text.lowercased()
        return mapHeaderMarkers.contains { lowered.contains($0) }
    }

    /// 링크·빈 줄·지도 머리말을 뺀 글자 줄. "[카카오맵] 성수 작은 책방"처럼 머리말 뒤에 이름이 붙어 오면 이름만 남긴다.
    /// 링크는 글자 그대로(퍼센트 인코딩 전 한글 주소 등) 찾아 지우도록 문자열 비교 대신 링크 감지로 지운다
    private static func contentLines(of text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { stripBracketHeader(removingWebURLs(from: $0)).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func removingWebURLs(from line: String) -> String {
        guard !line.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return line }
        let matches = detector.matches(in: line, range: NSRange(line.startIndex..., in: line))
        var result = line
        for match in matches.reversed() {
            guard let url = match.url, isWebURL(url), let range = Range(match.range, in: result) else { continue }
            result.removeSubrange(range)
        }
        return result
    }

    /// 지도 앱 머리말("[네이버 지도]"·"[카카오맵]")만 뗀다. "[스타벅스] 쿠폰" 같은 보통 글자의 대괄호는 그대로 둔다
    private static func stripBracketHeader(_ line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("["), let close = trimmed.firstIndex(of: "]") else { return line }
        let header = trimmed[trimmed.index(after: trimmed.startIndex)..<close].lowercased()
        guard mapHeaderMarkers.contains(where: { header.contains($0) }) else { return line }
        return String(trimmed[trimmed.index(after: close)...])
    }

    // MARK: - 장소 단서

    /// Apple 지도 링크는 쿼리(`name`·`q`·`address`·`ll`·`coordinate`)에서, 네이버·카카오 공유는 글자 줄(이름, 주소)에서 읽는다
    private static func placeQuery(url: URL, lines: [String]) -> MapPlaceQuery {
        var query = MapPlaceQuery()
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        }

        query.name = value("name") ?? value("q") ?? ""
        query.address = value("address") ?? ""
        if let coordinate = (value("ll") ?? value("coordinate") ?? value("sll")).flatMap(Self.coordinate(from:)) {
            query.latitude = coordinate.latitude
            query.longitude = coordinate.longitude
        }
        if query.name.isEmpty, let name = lines.first {
            query.name = name
            if query.address.isEmpty, lines.count > 1 { query.address = lines[1] }
        }
        return query
    }

    private static func coordinate(from text: String) -> (latitude: Double, longitude: Double)? {
        let parts = text.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 2, let latitude = parts[0], let longitude = parts[1],
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        return (latitude, longitude)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

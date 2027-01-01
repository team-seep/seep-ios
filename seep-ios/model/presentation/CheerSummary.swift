import Foundation

/// 응원 종류 (GH-196). rawValue 가 서버 `cheerLinks.cheers`의 키다. 순서대로 보인다
enum CheerKind: String, CaseIterable {
    case cheer
    case cando
    case congrats

    var title: String {
        switch self {
        case .cheer: return Strings.Cheer.Kind.cheer
        case .cando: return Strings.Cheer.Kind.cando
        case .congrats: return Strings.Cheer.Kind.congrats
        }
    }
}

/// 링크 하나가 받은 응원 수. 누가 보냈는지는 서버도 앱에 주지 않는다 (GH-196)
struct CheerSummary: Codable, Equatable {
    /// `CheerKind` rawValue → 수
    var counts: [String: Int] = [:]
    var lastCheerAt: Date?

    var total: Int { CheerKind.allCases.reduce(0) { $0 + count($1) } }

    func count(_ kind: CheerKind) -> Int { counts[kind.rawValue] ?? 0 }
}

import Compression
import Foundation

/// "어떻게 이뤘어요?" 링크 (GH-221): `https://{host}/r#v1.{base64url(deflate(JSON))}`.
/// 내용이 `#` 뒤에만 있어 서버로 가지 않는다. 웹(`firebase/hosting/how-to/codec.js`)과 같은 규칙이고,
/// 둘 다 `seep-iosTests/Features/HowTo/howToVectors.json`으로 테스트한다. 한쪽을 고치면 다른 쪽도 고친다
enum HowToLink {
    enum Limit {
        static let code = 16_000
        /// 푼 크기. 작은 링크가 큰 글로 풀리는 것을 막는다
        static let json = 10_240
        static let placeName = 60
        static let placeAddress = 120
    }

    private static let version = "v1."

    static func url(for plan: HowToPlan) -> URL? {
        guard let code = encode(plan) else { return nil }
        return URL(string: "https://\(WidgetDeepLink.togetherHost)/r#\(code)")
    }

    static func encode(_ plan: HowToPlan) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let json = try? encoder.encode(Payload(plan: plan)),
              let compressed = try? (json as NSData).compressed(using: .zlib) as Data else { return nil }
        let code = version + compressed.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        // 받는 쪽이 열 수 없는 링크는 보내지 않는다
        return decode(code) == nil ? nil : code
    }

    /// 규칙을 하나라도 어기면 일부만 살리지 않고 nil
    static func decode(_ code: String) -> HowToPlan? {
        guard code.utf8.count <= Limit.code, code.hasPrefix(version) else { return nil }
        let body = code.dropFirst(version.count)
        guard !body.isEmpty, body.utf8.allSatisfy(isBase64URL) else { return nil }
        var base64 = body.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let compressed = Data(base64Encoded: base64), let json = inflate(compressed),
              let payload = try? JSONDecoder().decode(Payload.self, from: json) else { return nil }
        return payload.plan
    }

    private static func isBase64URL(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"),
             UInt8(ascii: "-"), UInt8(ascii: "_"):
            return true
        default:
            return false
        }
    }

    /// 버퍼를 한도보다 1바이트만 크게 잡아, 넘치면 거기서 멈춘다
    private static func inflate(_ data: Data) -> Data? {
        let capacity = Limit.json + 1
        var result = Data(count: capacity)
        let count = result.withUnsafeMutableBytes { destination in
            data.withUnsafeBytes { source in
                guard let output = destination.bindMemory(to: UInt8.self).baseAddress,
                      let input = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(output, capacity, input, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard count > 0, count <= Limit.json else { return nil }
        return result.prefix(count)
    }
}

// MARK: - 링크 JSON

/// 주소가 짧아야 해서 키가 한 글자다. 뜻은 `codec.js` 머리 주석에 있다
private struct Payload: Codable {
    struct Duration: Codable {
        var y: Int?
        var m: Int?
        var d: Int?
    }

    struct Budget: Codable {
        struct Item: Codable {
            let title: String
            let amount: Int

            init(title: String, amount: Int) {
                self.title = title
                self.amount = amount
            }

            init(from decoder: Decoder) throws {
                var container = try decoder.unkeyedContainer()
                title = try container.decode(String.self)
                amount = try container.decode(Int.self)
                guard container.isAtEnd else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "[이름, 금액]")
                }
            }

            func encode(to encoder: Encoder) throws {
                var container = encoder.unkeyedContainer()
                try container.encode(title)
                try container.encode(amount)
            }
        }

        var c: String
        var t: Int?
        var i: [Item]?
    }

    struct Place: Codable {
        var n: String
        var a: String?
        var y: Double
        var x: Double
    }

    var e: String?
    var t: String
    var c: String
    var s: [String]?
    var d: Duration?
    var b: Budget?
    var p: Place?
    var w: String?
}

// MARK: 보내기 — 한도에 맞춰 자른다

extension Payload {
    init(plan: HowToPlan) {
        e = Self.nonEmpty(TogetherText.emoji(plan.emoji))
        t = Self.clean(plan.title, limit: WishFormViewModel.titleMaxLength)
        c = Self.code(of: plan.category)
        let steps = plan.steps.map { Self.clean($0, limit: WishStep.maxTitleLength) }.filter { !$0.isEmpty }
        s = steps.isEmpty ? nil : steps
        d = plan.duration.map { Duration(y: Self.positive($0.years), m: Self.positive($0.months), d: Self.positive($0.days)) }
        b = plan.budget.map { budget in
            let items = budget.items.map { Budget.Item(title: Self.clean($0.title, limit: WishBudgetItem.titleMaxLength), amount: $0.amount) }
            return Budget(c: budget.currency, t: items.isEmpty ? budget.total : nil, i: items.isEmpty ? nil : items)
        }
        p = plan.place.map { place in
            Place(
                n: Self.clean(place.name, limit: HowToLink.Limit.placeName),
                a: Self.nonEmpty(Self.clean(place.address, limit: HowToLink.Limit.placeAddress)),
                y: place.latitude,
                x: place.longitude
            )
        }
        w = plan.word.map { Self.clean($0, limit: HowToPlan.wordMaxLength) }.flatMap(Self.nonEmpty)
    }

    private static func clean(_ text: String, limit: Int) -> String {
        let line = String(text.map { hasControl(String($0)) ? " " : $0 }).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(line.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func nonEmpty(_ text: String) -> String? { text.isEmpty ? nil : text }
    private static func positive(_ value: Int) -> Int? { value > 0 ? value : nil }

    private static func code(of category: Category) -> String {
        switch category {
        case .wantToDo: return "do"
        case .wantToGet: return "get"
        case .wantToGo: return "go"
        }
    }

    private static func hasControl(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            $0.properties.generalCategory == .control || $0.value == 0x2028 || $0.value == 0x2029
        }
    }
}

// MARK: 받기 — 한도를 넘으면 링크 전체를 버린다

extension Payload {
    var plan: HowToPlan? {
        guard let category = Self.category(of: c),
              Self.isText(t, limit: WishFormViewModel.titleMaxLength),
              (e ?? "").utf16.count <= TogetherText.emojiMaxLength, !Self.hasControl(e ?? ""),
              (s ?? []).count <= WishStep.maxCount,
              (s ?? []).allSatisfy({ Self.isText($0, limit: WishStep.maxTitleLength) }),
              w.map({ Self.isText($0, limit: HowToPlan.wordMaxLength) }) ?? true else { return nil }

        var plan = HowToPlan(emoji: e ?? "", title: t, category: category, steps: s ?? [], word: w)
        if let d {
            guard let duration = d.value else { return nil }
            plan.duration = duration
        }
        if let b {
            guard let budget = b.value(category: category) else { return nil }
            plan.budget = budget
        }
        if let p {
            guard category == .wantToGo, let place = p.value else { return nil }
            plan.place = place
        }
        return plan
    }

    private static func category(of code: String) -> Category? {
        switch code {
        case "do": return .wantToDo
        case "get": return .wantToGet
        case "go": return .wantToGo
        default: return nil
        }
    }

    fileprivate static func isText(_ text: String, limit: Int) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasControl(text) && text.count <= limit
    }
}

extension Payload.Duration {
    fileprivate var value: HowToPlan.Duration? {
        let value = HowToPlan.Duration(years: y ?? 0, months: m ?? 0, days: d ?? 0)
        guard (0...100).contains(value.years), (0...11).contains(value.months), (0...31).contains(value.days),
              value != HowToPlan.Duration() else { return nil }
        return value
    }
}

extension Payload.Budget {
    /// 항목이 있으면 합계는 적힌 값을 믿지 않고 다시 더한다
    fileprivate func value(category: Category) -> HowToPlan.Budget? {
        let rows = i ?? []
        guard AmountFormatter.supportedCurrencies.contains(c), rows.count <= WishBudgetItem.maxCount,
              category != .wantToGet || rows.isEmpty,
              rows.allSatisfy({ Payload.isText($0.title, limit: WishBudgetItem.titleMaxLength) && Self.isAmount($0.amount) })
        else { return nil }
        let total = rows.isEmpty ? (t ?? 0) : min(rows.reduce(0) { $0 + $1.amount }, WishSaving.maxAmount)
        guard Self.isAmount(total) else { return nil }
        return HowToPlan.Budget(currency: c, total: total, items: rows.map { .init(title: $0.title, amount: $0.amount) })
    }

    private static func isAmount(_ amount: Int) -> Bool {
        amount >= 1 && amount <= WishSaving.maxAmount
    }
}

extension Payload.Place {
    fileprivate var value: WishPlace? {
        guard Payload.isText(n, limit: HowToLink.Limit.placeName),
              a.map({ Payload.isText($0, limit: HowToLink.Limit.placeAddress) }) ?? true,
              abs(y) <= 90, abs(x) <= 180 else { return nil }
        return WishPlace(name: n, address: a ?? "", latitude: y, longitude: x)
    }
}

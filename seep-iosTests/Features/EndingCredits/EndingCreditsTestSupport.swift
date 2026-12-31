import CoreGraphics
import Foundation

@testable import seep_ios

/// 엔딩 크레딧 테스트가 같이 쓰는 위시·사진 (GH-212)
enum EndingCreditsFixture {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()

    static func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? Date()
    }

    static func steps(count: Int, doneCount: Int) -> [WishStep] {
        (0..<count).map { WishStep(id: "s\($0)", title: "단계\($0 + 1)", isDone: $0 < doneCount, order: $0) }
    }

    /// 저장소처럼 최신순으로 돌려준다
    static func journals(count: Int) -> [WishJournal] {
        WishJournal.latestFirst((0..<count).map { WishJournal(id: "j\($0)", text: "일지\($0 + 1)", createdAt: date(2026, 5, $0 + 1)) })
    }

    /// 모든 기록이 있는 이룬 싶. 2026-04-16 → 12-19 = 247일
    static func fullWish() -> Wish {
        Wish(
            id: "wish-1",
            emoji: "🏔️",
            category: .wantToGo,
            title: "한라산 백록담 오르기",
            finishDate: date(2026, 12, 19),
            steps: steps(count: 4, doneCount: 4),
            targetAmount: 500_000,
            savings: [WishSaving(amount: 120_000), WishSaving(amount: 200_000)],
            journals: journals(count: 2),
            memo: "비밀메모",
            companions: [WishCompanion(personId: "p1", name: "지우"), WishCompanion(personId: "p2", name: "엄마")],
            isSuccess: true,
            finishNote: "다음엔 눈 올 때 또 오자",
            link: "https://secret.example.com",
            place: WishPlace(name: "비밀장소", address: "비밀주소", latitude: 33.3, longitude: 126.5),
            futureLetter: "비밀편지",
            finishPhotoFileName: "wish-1-a.jpg",
            createdAt: date(2026, 4, 16)
        )
    }

    /// 제목만 있는 이룬 싶
    static func bareWish(createdAt: Date = date(2026, 4, 16)) -> Wish {
        Wish(id: "wish-1", title: "하늘 보기", finishDate: date(2026, 12, 19), isSuccess: true, createdAt: createdAt)
    }

    static func image(width: Int = 40, height: Int = 50) -> CGImage? {
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(red: 0.4, green: 0.7, blue: 0.9, alpha: 1)
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context?.makeImage()
    }
}

import CoreGraphics
import XCTest

@testable import seep_ios

/// 이룬 싶 탭 "1년 전 오늘 이룬 싶" 카드 (GH-131 R-1 ~ R-5, TC-1 ~ TC-5, TC-9, TC-10)
final class OnThisDayCardFeatureTests: ViewModelTestCase {
    private var wishRepository: MockWishRepository!
    private var photoStorage: MockWishPhotoStorage!
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }()

    override func setUp() {
        super.setUp()
        wishRepository = MockWishRepository()
        photoStorage = MockWishPhotoStorage()
    }

    override func tearDown() {
        wishRepository = nil
        photoStorage = nil
        super.tearDown()
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? Date()
    }

    private func finishedWish(
        id: String,
        title: String = "위시",
        finishDate: Date,
        note: String = "",
        photoFileName: String = "",
        finishPhotoFileName: String = ""
    ) -> Wish {
        Wish(
            id: id,
            emoji: "🌌",
            title: title,
            finishDate: finishDate,
            isSuccess: true,
            finishNote: note,
            photoFileName: photoFileName,
            finishPhotoFileName: finishPhotoFileName
        )
    }

    private func makeSut(now: Date) -> FinishedViewModel {
        FinishedViewModel(dependency: .init(
            wishRepository: wishRepository,
            remoteConfigRepository: StubRemoteConfigRepository(period: nil),
            logManager: logManager,
            notificationManager: MockNotificationManager(),
            linkPreviewCache: MockLinkPreviewCache(),
            photoStorage: photoStorage,
            now: { now },
            calendar: calendar
        ))
    }

    // MARK: TC-1

    func test_GH131_TC1_1년전오늘이룬싶이있으면_카드에1년전과그위시가들어있다() {
        // Given: 2025-11-09에 이룬 싶, 오늘 2026-11-09
        let wish = finishedWish(id: "aurora", title: "오로라 보러 가기", finishDate: date(2025, 11, 9), note: "생각보다 훨씬 초록색이었다")
        wishRepository.fetchAllFinishedWishesResult = [wish, finishedWish(id: "other", finishDate: date(2025, 11, 10))]
        let sut = makeSut(now: date(2026, 11, 9, hour: 9))

        // When
        sut.send(.onAppear)

        // Then
        let card = sut.state.onThisDay
        XCTAssertNotNil(card)
        XCTAssertEqual(card?.rows.map(\.id), ["aurora"])
        XCTAssertEqual(card?.rows.first?.yearsAgo, 1)
        XCTAssertEqual(card?.totalCount, 1)
        XCTAssertEqual(card?.isGrouped, false)
        XCTAssertEqual(card?.rows.first?.finishDay, calendar.startOfDay(for: date(2025, 11, 9)))
        XCTAssertEqual(Strings.Finished.OnThisDay.singleTitleFormat(1), "1년 전 오늘 이룬 싶")
    }

    func test_GH131_TC1_사진이있으면_이룬날사진을위시사진보다먼저썸네일로읽는다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "aurora", finishDate: date(2025, 11, 9), photoFileName: "wish.jpg", finishPhotoFileName: "finish.jpg")
        ]
        let sut = makeSut(now: date(2026, 11, 9))
        sut.send(.onAppear)

        // When
        sut.send(.loadOnThisDayThumbnail(wishId: "aurora", maxPixelSize: 168))

        // Then
        XCTAssertEqual(photoStorage.loadThumbnailCalls.map(\.fileName), ["finish.jpg"])
    }

    func test_GH131_TC1_이룬날사진을바꾸면_새파일이름으로썸네일을다시읽는다() {
        // Given: 사진 A 썸네일을 읽은 뒤
        photoStorage.thumbnailResult = CGImage.onePixel
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "aurora", finishDate: date(2025, 11, 9), finishPhotoFileName: "a.jpg")]
        let sut = makeSut(now: date(2026, 11, 9))
        sut.send(.onAppear)
        sut.send(.loadOnThisDayThumbnail(wishId: "aurora", maxPixelSize: 168))

        // When: 사진을 B로 바꾸고 탭으로 돌아온다
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "aurora", finishDate: date(2025, 11, 9), finishPhotoFileName: "b.jpg")]
        sut.send(.onAppear)
        sut.send(.loadOnThisDayThumbnail(wishId: "aurora", maxPixelSize: 168))

        // Then
        XCTAssertEqual(photoStorage.loadThumbnailCalls.map(\.fileName), ["a.jpg", "b.jpg"])
        XCTAssertNotNil(sut.state.onThisDay?.rows.first.flatMap { sut.thumbnail(for: $0.wish) })
    }

    func test_GH131_TC1_사진파일이아직없다가받으면_다시읽을때썸네일을다시청한다() {
        // Given: 동기화로 받은 위시인데 사진 파일이 아직 없다
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "aurora", finishDate: date(2025, 11, 9), finishPhotoFileName: "a.jpg")]
        let sut = makeSut(now: date(2026, 11, 9))
        sut.send(.onAppear)
        sut.send(.loadOnThisDayThumbnail(wishId: "aurora", maxPixelSize: 168))
        XCTAssertNil(sut.state.onThisDay?.rows.first.flatMap { sut.thumbnail(for: $0.wish) })

        // When: 사진을 받아 탭이 다시 읽는다(줄의 onAppear 는 다시 오지 않는다)
        photoStorage.thumbnailResult = CGImage.onePixel
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(photoStorage.loadThumbnailCalls.map(\.fileName), ["a.jpg", "a.jpg"])
        XCTAssertEqual(photoStorage.loadThumbnailCalls.last?.maxPixelSize, 168)
        XCTAssertNotNil(sut.state.onThisDay?.rows.first.flatMap { sut.thumbnail(for: $0.wish) })
    }

    // MARK: TC-2

    func test_GH131_TC2_오늘이룬싶만있으면_카드가없다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "today", finishDate: date(2026, 11, 9, hour: 8))]
        let sut = makeSut(now: date(2026, 11, 9, hour: 9))

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertNil(sut.state.onThisDay)
    }

    func test_GH131_TC2_완료가풀린싶은_같은날이어도카드에없다() {
        // Given: 이룬 날은 남아 있지만 완료가 풀렸다
        var wish = finishedWish(id: "undone", finishDate: date(2025, 11, 9))
        wish.isSuccess = false
        wishRepository.fetchAllFinishedWishesResult = [wish]
        let sut = makeSut(now: date(2026, 11, 9))

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertNil(sut.state.onThisDay)
    }

    // MARK: TC-3

    func test_GH131_TC3_여러해의싶4개면_최근해순으로3줄이고_묶음제목개수는4다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "2021", finishDate: date(2021, 11, 9)),
            finishedWish(id: "2023", finishDate: date(2023, 11, 9)),
            finishedWish(id: "2025", finishDate: date(2025, 11, 9)),
            finishedWish(id: "2022", finishDate: date(2022, 11, 9))
        ]
        let sut = makeSut(now: date(2026, 11, 9))

        // When
        sut.send(.onAppear)

        // Then
        let card = sut.state.onThisDay
        XCTAssertEqual(card?.rows.map(\.id), ["2025", "2023", "2022"])
        XCTAssertEqual(card?.rows.map(\.yearsAgo), [1, 3, 4])
        XCTAssertEqual(card?.totalCount, 4)
        XCTAssertEqual(card?.isGrouped, true)
        XCTAssertEqual(Strings.Finished.OnThisDay.groupTitleFormat(4), "예전 오늘 이룬 싶 4개")
        XCTAssertEqual(
            Strings.Finished.OnThisDay.rowDetailFormat(Strings.Finished.OnThisDay.yearsAgoFormat(3), "2023년 11월 9일"),
            "3년 전 · 2023년 11월 9일"
        )
    }

    // MARK: TC-4

    func test_GH131_TC4_2월29일에이룬싶은_윤년이아닌해2월28일카드에보인다() {
        // Given: 2024-02-29에 이룬 싶, 오늘 2025-02-28
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "leap", finishDate: date(2024, 2, 29))]
        let sut = makeSut(now: date(2025, 2, 28))

        // When
        sut.send(.onAppear)

        // Then
        XCTAssertEqual(sut.state.onThisDay?.rows.map(\.id), ["leap"])
    }

    func test_GH131_TC4_윤년에는_2월29일에이룬싶이2월29일에만보인다() {
        // Given: 2024-02-29·2027-02-28에 이룬 싶, 2028년은 윤년
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "leap", finishDate: date(2024, 2, 29)),
            finishedWish(id: "feb28", finishDate: date(2027, 2, 28))
        ]

        // When
        let feb28 = makeSut(now: date(2028, 2, 28))
        feb28.send(.onAppear)
        let feb29 = makeSut(now: date(2028, 2, 29))
        feb29.send(.onAppear)

        // Then
        XCTAssertEqual(feb28.state.onThisDay?.rows.map(\.id), ["feb28"])
        XCTAssertEqual(feb29.state.onThisDay?.rows.map(\.id), ["leap"])
    }

    // MARK: TC-5

    func test_GH131_TC5_카드의줄을누르면_그위시상세이룬싶으로간다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [finishedWish(id: "aurora", finishDate: date(2025, 11, 9))]
        let sut = makeSut(now: date(2026, 11, 9))
        sut.send(.onAppear)

        // When
        sut.send(.tapOnThisDayWish(id: "aurora"))

        // Then
        XCTAssertEqual(sut.route, .push(.wishDetail(id: "aurora", isFinished: true)))
    }

    // MARK: TC-9

    func test_GH131_TC9_카드의줄을누르면_on_this_day_wish클릭로그가years_ago와함께1건간다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "2025", finishDate: date(2025, 11, 9)),
            finishedWish(id: "2023", finishDate: date(2023, 11, 9))
        ]
        let sut = makeSut(now: date(2026, 11, 9))
        sut.send(.onAppear)

        // When
        sut.send(.tapOnThisDayWish(id: "2023"))

        // Then
        let events = clickEvents(objectId: .onThisDayWish)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.screen, .finished)
        XCTAssertEqual(events.first?.extraParameters?[.objectType] as? LogObjectType, .button)
        XCTAssertEqual(events.first?.extraParameters?[.yearsAgo] as? Int, 3)
    }

    // MARK: TC-10

    func test_GH131_TC10_카드가처음보이면_on_this_day_card노출로그가count와함께1건이고_같은진입에서중복없다() {
        // Given
        wishRepository.fetchAllFinishedWishesResult = [
            finishedWish(id: "2025", finishDate: date(2025, 11, 9)),
            finishedWish(id: "2023", finishDate: date(2023, 11, 9))
        ]
        let sut = makeSut(now: date(2026, 11, 9))
        sut.send(.onAppear)

        // When: 스크롤로 다시 나타나고, 탭을 다시 열어도
        sut.send(.onThisDayAppeared)
        sut.send(.onThisDayAppeared)
        sut.send(.onAppear)
        sut.send(.onThisDayAppeared)

        // Then
        let impressions = logManager.sentEvents.filter { event in
            event.name == .impression && (event.extraParameters?[.objectId] as? LogObjectId) == .onThisDayCard
        }
        XCTAssertEqual(impressions.count, 1)
        XCTAssertEqual(impressions.first?.screen, .finished)
        XCTAssertEqual(impressions.first?.extraParameters?[.objectType] as? LogObjectType, .card)
        XCTAssertEqual(impressions.first?.extraParameters?[.count] as? Int, 2)
    }

    func test_GH131_TC10_카드가없으면_노출로그를보내지않는다() {
        // Given
        let sut = makeSut(now: date(2026, 11, 9))
        sut.send(.onAppear)

        // When
        sut.send(.onThisDayAppeared)

        // Then
        XCTAssertTrue(logManager.sentEvents.isEmpty)
    }
}

private extension CGImage {
    /// 썸네일 자리를 채울 1×1 이미지
    static var onePixel: CGImage? {
        CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )?.makeImage()
    }
}

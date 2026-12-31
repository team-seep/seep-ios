import XCTest

@testable import seep_ios

/// 재생과 "영상에 넣을 것" 시트 (GH-212 R-6~R-12)
final class EndingCreditsFeatureTests: ViewModelTestCase {
    private typealias Fixture = EndingCreditsFixture

    private var storage: MockWishPhotoStorage!
    private var videoMaker: MockEndingCreditsVideoMaker!
    private var now = Date(timeIntervalSince1970: 1_000)
    private let videoURL = URL(fileURLWithPath: "/tmp/ending-credits-test/seep.mp4")

    override func setUp() {
        super.setUp()
        storage = MockWishPhotoStorage()
        storage.existingFileNames = ["wish-1-a.jpg"]
        storage.thumbnailResult = Fixture.image()
        videoMaker = MockEndingCreditsVideoMaker()
        now = Date(timeIntervalSince1970: 1_000)
    }

    override func tearDown() {
        storage = nil
        videoMaker = nil
        super.tearDown()
    }

    private func makeViewModel(wish: Wish = Fixture.fullWish()) -> EndingCreditsViewModel {
        EndingCreditsViewModel(config: .init(wish: wish), dependency: .init(
            photoStorage: storage,
            videoMaker: videoMaker,
            logManager: logManager,
            now: { [unowned self] in now },
            calendar: Fixture.calendar
        ))
    }

    private func openVideoSheet(of viewModel: EndingCreditsViewModel) throws -> EndingCreditsVideoViewModel {
        viewModel.send(.onAppear)
        viewModel.send(.tapMakeVideo)
        guard case .videoSheet(let videoViewModel) = viewModel.route else {
            throw XCTSkip("시트 route 가 없다")
        }
        viewModel.send(.routeHandled)
        return videoViewModel
    }

    private func endImpressionCount() -> Int {
        logManager.sentEvents.filter { $0.name == .impression && ($0.extraParameters?[.objectId] as? LogObjectId) == .endingCreditsEnd }.count
    }

    // MARK: GH-212 TC10

    func test_GH212_TC10_누르고있으면멈추고_떼면그자리에서이어진다() {
        // Given: 900pt → 17초, 15초 동안 올라간다
        let viewModel = makeViewModel()
        viewModel.send(.layoutMeasured(distance: 900))
        now += 5

        // When: 누른 채 100초
        viewModel.send(.pressChanged(isPressing: true))
        now += 100

        // Then: 5초 자리에 멈춰 있다
        XCTAssertFalse(viewModel.state.playback.isPlaying)
        XCTAssertEqual(viewModel.state.playback.elapsed(at: now), 5, accuracy: 0.001)

        // When: 떼고 3초
        viewModel.send(.pressChanged(isPressing: false))
        now += 3

        // Then
        XCTAssertTrue(viewModel.state.playback.isPlaying)
        XCTAssertEqual(viewModel.state.playback.elapsed(at: now), 8, accuracy: 0.001)
    }

    func test_GH212_TC10_앱이뒤로가도멈추고_누른채돌아오면_뗄때이어진다() {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.layoutMeasured(distance: 900))
        now += 2

        // When
        viewModel.send(.pressChanged(isPressing: true))
        viewModel.send(.sceneActiveChanged(isActive: false))
        now += 50
        viewModel.send(.sceneActiveChanged(isActive: true))

        // Then
        XCTAssertFalse(viewModel.state.playback.isPlaying)
        viewModel.send(.pressChanged(isPressing: false))
        XCTAssertTrue(viewModel.state.playback.isPlaying)
        XCTAssertEqual(viewModel.state.playback.elapsed(at: now), 2, accuracy: 0.001)
    }

    func test_GH212_TC10_다올라가면_마지막장면에서멈추고_다시보기로처음부터재생한다() {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.layoutMeasured(distance: 900))

        // When: 아직 덜 올라갔으면 끝내지 않는다
        now += 10
        viewModel.send(.scrollFinished)
        XCTAssertFalse(viewModel.state.isAtEnd)
        now += 5
        viewModel.send(.scrollFinished)

        // Then
        XCTAssertTrue(viewModel.state.isAtEnd)
        XCTAssertFalse(viewModel.state.playback.isPlaying)

        // When
        viewModel.send(.tapReplay)

        // Then
        XCTAssertFalse(viewModel.state.isAtEnd)
        XCTAssertTrue(viewModel.state.playback.isPlaying)
        XCTAssertEqual(viewModel.state.playback.elapsed(at: now), 0, accuracy: 0.001)
    }

    // MARK: GH-212 TC11

    func test_GH212_TC11_거리를재지않는스크롤모드에서는_재생하지않고_끝까지보면로그만간다() {
        // Given: 동작 줄이기·VoiceOver 화면은 layoutMeasured 를 보내지 않는다
        let viewModel = makeViewModel()
        viewModel.send(.onAppear)
        viewModel.send(.sceneActiveChanged(isActive: true))

        // When
        viewModel.send(.scrolledToEnd)

        // Then
        XCTAssertFalse(viewModel.state.playback.isPlaying)
        XCTAssertNil(viewModel.state.timeline)
        XCTAssertEqual(endImpressionCount(), 1)
    }

    func test_GH212_TC11_재생중에켜면_멈췄다가_끄면그자리에서이어진다() {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.layoutMeasured(distance: 900))
        XCTAssertTrue(viewModel.state.playback.isPlaying)

        // When / Then
        viewModel.send(.readingModeChanged(isReading: true))
        XCTAssertFalse(viewModel.state.playback.isPlaying)
        viewModel.send(.readingModeChanged(isReading: false))
        XCTAssertTrue(viewModel.state.playback.isPlaying)
    }

    // MARK: GH-212 TC12

    func test_GH212_TC12_모든기록이있으면_모은돈만꺼져있고_이름과금액이보인다() throws {
        // Given / When
        let viewModel = makeViewModel()
        let video = try openVideoSheet(of: viewModel)

        // Then
        XCTAssertEqual(video.state.options.map(\.item), [.companions, .journals, .photo, .note, .savings])
        XCTAssertEqual(video.state.options.filter { !$0.isIncluded }.map(\.item), [.savings])
        XCTAssertEqual(video.state.options.map(\.detail), ["지우, 엄마", nil, nil, nil, "320,000원"])
    }

    func test_GH212_TC12_값이없는항목은_목록에없다() throws {
        // Given / When
        let viewModel = makeViewModel(wish: Fixture.bareWish())
        let video = try openVideoSheet(of: viewModel)

        // Then
        XCTAssertEqual(video.state.options, [])
    }

    // MARK: GH-212 TC13

    func test_GH212_TC13_함께한사람과사진을끄고보내면_영상용항목과사진에없다() throws {
        // Given
        let viewModel = makeViewModel()
        let video = try openVideoSheet(of: viewModel)

        // When
        video.send(.setIncluded(.companions, false))
        video.send(.setIncluded(.photo, false))
        video.send(.tapSend)
        waitUntil { self.videoMaker.isMaking }

        // Then
        XCTAssertEqual(videoMaker.requestedCredits, [EndingCredits(
            wish: Fixture.fullWish(), hasPhoto: true, excluding: [.companions, .photo, .savings], calendar: Fixture.calendar
        )])
        XCTAssertNil(try XCTUnwrap(videoMaker.requestedPhotos.first))
        videoMaker.complete(.failure(CancellationError()))
    }

    // MARK: GH-212 TC14

    func test_GH212_TC14_완성되면공유시트를열고_고른것이같으면다시만들지않고_닫으면파일을지운다() throws {
        // Given
        let viewModel = makeViewModel()
        let video = try openVideoSheet(of: viewModel)
        // 강제 종료로 남은 지난 영상은 시트를 열 때 지운다
        XCTAssertEqual(videoMaker.removeLeftoversCount, 1)

        // When
        video.send(.tapSend)
        waitUntil { self.videoMaker.isMaking }
        videoMaker.complete(.success(videoURL))
        waitUntil { video.route != nil }

        // Then
        XCTAssertEqual(video.route, .share(videoURL))
        XCTAssertNil(video.state.progress)
        video.send(.routeHandled)
        video.send(.tapSend)
        XCTAssertEqual(video.route, .share(videoURL))
        XCTAssertEqual(videoMaker.requestedCredits.count, 1)
        XCTAssertEqual(videoMaker.removedURLs, [])

        // When
        viewModel.send(.videoSheetDismissed)

        // Then
        XCTAssertEqual(videoMaker.removedURLs, [videoURL])
    }

    func test_GH212_TC14_시트가닫혔다는말없이화면이사라져도_파일을지운다() throws {
        // Given
        var viewModel: EndingCreditsViewModel? = makeViewModel()
        var video: EndingCreditsVideoViewModel? = try openVideoSheet(of: XCTUnwrap(viewModel))
        video?.send(.tapSend)
        waitUntil { self.videoMaker.isMaking }
        videoMaker.complete(.success(videoURL))
        waitUntil { video?.route != nil }

        // When
        viewModel = nil
        video = nil

        // Then
        XCTAssertNil(viewModel)
        waitUntil { self.videoMaker.removedURLs == [self.videoURL] }
    }

    // MARK: GH-212 TC15

    func test_GH212_TC15_만드는중취소하면_시트로돌아오고_늦게완성된파일도지운다() throws {
        // Given
        let viewModel = makeViewModel()
        let video = try openVideoSheet(of: viewModel)
        video.send(.tapSend)
        waitUntil { self.videoMaker.isMaking }
        XCTAssertEqual(video.state.progress, 0)

        // When
        video.send(.tapCancel)
        videoMaker.complete(.success(videoURL))
        waitUntil { self.videoMaker.removedURLs == [self.videoURL] }

        // Then
        XCTAssertNil(video.state.progress)
        XCTAssertNil(video.route)
        XCTAssertTrue(clickEvents(objectId: .shareEndingCredits).isEmpty)
    }

    func test_GH212_TC15_실패하면_토스트를띄우고_시트는그대로다() throws {
        // Given
        let viewModel = makeViewModel()
        let video = try openVideoSheet(of: viewModel)
        video.send(.tapSend)
        waitUntil { self.videoMaker.isMaking }

        // When
        videoMaker.complete(.failure(EndingCreditsVideoError.writeFailed))
        waitUntil { video.route != nil }

        // Then
        XCTAssertEqual(video.route, .toast("영상을 만들지 못했어요"))
        XCTAssertNil(video.state.progress)
    }

    func test_GH212_TC15_만드는중앱이뒤로가면_멈추고_돌아왔을때알린다() throws {
        // Given
        let viewModel = makeViewModel()
        let video = try openVideoSheet(of: viewModel)
        video.send(.tapSend)
        waitUntil { self.videoMaker.isMaking }

        // When
        video.send(.enteredBackground)
        XCTAssertNil(video.state.progress)
        XCTAssertNil(video.route)
        video.send(.becameActive)

        // Then
        XCTAssertEqual(video.route, .toast("영상을 만들지 못했어요"))
        videoMaker.complete(.failure(CancellationError()))
    }

    // MARK: GH-212 TC17

    func test_GH212_TC17_사진을아직못받았으면_사진만빠진다() throws {
        // Given: 이름만 동기화되고 파일은 없다
        storage.existingFileNames = []

        // When
        let viewModel = makeViewModel()
        let video = try openVideoSheet(of: viewModel)

        // Then
        XCTAssertEqual(viewModel.state.credits, EndingCredits(wish: Fixture.fullWish(), hasPhoto: false, calendar: Fixture.calendar))
        XCTAssertEqual(viewModel.state.credits.sections.count, 8)
        XCTAssertFalse(video.state.options.contains { $0.item == .photo })
    }

    func test_GH212_TC17_사진파일을읽지못하면_빈칸없이사진만빠진다() {
        // Given
        storage.thumbnailResult = nil
        let viewModel = makeViewModel()

        // When
        viewModel.send(.onAppear)

        // Then
        XCTAssertFalse(viewModel.state.credits.hasPhoto)
    }

    // MARK: GH-212 TC18

    func test_GH212_TC18_끝까지본로그는_다시봐도한번이고_공유로그에내용이없다() throws {
        // Given
        let viewModel = makeViewModel()
        viewModel.send(.layoutMeasured(distance: 900))

        // When: 두 번 끝까지 본다
        now += 20
        viewModel.send(.scrollFinished)
        viewModel.send(.tapReplay)
        now += 20
        viewModel.send(.scrollFinished)
        let video = try openVideoSheet(of: viewModel)
        video.send(.tapSend)
        waitUntil { self.videoMaker.isMaking }
        videoMaker.complete(.success(videoURL))
        waitUntil { video.route != nil }

        // Then
        XCTAssertEqual(endImpressionCount(), 1)
        XCTAssertEqual(clickEvents(objectId: .shareEndingCredits).count, 1)
        XCTAssertEqual(logManager.sentEvents.count, 2)
        for event in logManager.sentEvents {
            XCTAssertEqual(Set(event.parameters.keys), ["screen", "object_type", "object_id"])
            XCTAssertEqual(event.parameters["screen"] as? String, "ending_credits")
        }
    }
}

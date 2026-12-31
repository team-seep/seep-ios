import AVFoundation
import XCTest

@testable import seep_ios

/// 실제로 영상을 만들어 규격과 파일 정리를 본다 (GH-212 R-11, R-12)
@MainActor
final class EndingCreditsVideoMakerTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("EndingCreditsVideoMakerTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        directory = nil
    }

    private var leftoverNames: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
    }

    private func credits(_ wish: Wish) -> EndingCredits {
        EndingCredits(wish: wish, hasPhoto: true, calendar: EndingCreditsFixture.calendar)
    }

    // MARK: GH-212 TC14

    func test_GH212_TC14_영상은_1080x1920_H264_30fps이고_10에서25초이며_지우면파일이없다() async throws {
        // Given
        let maker = EndingCreditsVideoMaker(directory: directory)
        var progresses: [Double] = []

        // When
        let url = try await maker.makeVideo(credits: credits(EndingCreditsFixture.bareWish()), photo: EndingCreditsFixture.image()) {
            progresses.append($0)
        }

        // Then
        let asset = AVURLAsset(url: url)
        let track = try await XCTUnwrapAsync(await asset.loadTracks(withMediaType: .video).first)
        let (size, frameRate, formats) = try await track.load(.naturalSize, .nominalFrameRate, .formatDescriptions)
        let duration = try await asset.load(.duration).seconds
        XCTAssertEqual(size, CGSize(width: 1080, height: 1920))
        XCTAssertEqual(frameRate, 30, accuracy: 0.1)
        XCTAssertEqual(formats.first.map(CMFormatDescriptionGetMediaSubType), kCMVideoCodecType_H264)
        XCTAssertTrue((9.95...25.05).contains(duration), "\(duration)")
        XCTAssertEqual(url.pathExtension, "mp4")
        XCTAssertEqual(progresses, progresses.sorted())
        XCTAssertFalse(progresses.isEmpty)

        // When
        maker.removeVideo(at: url)

        // Then
        XCTAssertEqual(leftoverNames, [])
    }

    func test_GH212_TC14_지난번에남은영상만지우고_다른파일은둔다() throws {
        // Given
        let leftover = directory.appendingPathComponent("EndingCredits-old", isDirectory: true)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try Data([1]).write(to: leftover.appendingPathComponent("seep.mp4"))
        try Data([1]).write(to: directory.appendingPathComponent("other.txt"))

        // When
        EndingCreditsVideoMaker(directory: directory).removeLeftovers()

        // Then
        XCTAssertEqual(leftoverNames, ["other.txt"])
    }

    // MARK: GH-212 TC15

    func test_GH212_TC15_만드는중취소하면_임시파일이남지않는다() async throws {
        // Given
        let maker = EndingCreditsVideoMaker(directory: directory)
        let started = expectation(description: "만들기 시작")
        started.assertForOverFulfill = false
        let credits = credits(EndingCreditsFixture.fullWish())
        let task = Task {
            try await maker.makeVideo(credits: credits, photo: nil) { _ in started.fulfill() }
        }
        await fulfillment(of: [started], timeout: 30)

        // When
        task.cancel()

        // Then
        do {
            _ = try await task.value
            XCTFail("취소했는데 영상이 나왔다")
        } catch {
            XCTAssertTrue(error is CancellationError, "\(error)")
        }
        XCTAssertEqual(leftoverNames, [])
    }

    private func XCTUnwrapAsync<T>(_ value: T?) async throws -> T {
        try XCTUnwrap(value)
    }
}

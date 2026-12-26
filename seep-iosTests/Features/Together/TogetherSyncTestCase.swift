import XCTest

@testable import seep_ios

/// 두 사람의 기기가 서버 하나를 같이 쓰는 준비 (GH-201)
class TogetherSyncTestCase: XCTestCase {
    var server: FakeSyncServer!
    var shared: FakeTogetherStore.Shared!
    /// 초대하는 민준
    var minjun: TogetherTestDevice!
    /// 받는 지은
    var jieun: TogetherTestDevice!
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    var endDate: Date { start.addingTimeInterval(48 * 86_400) }

    override func setUpWithError() throws {
        try super.setUpWithError()
        AppLanguage.shared.select(nil)
        server = FakeSyncServer()
        shared = FakeTogetherStore.Shared()
        minjun = try makeDevice("minjun")
        jieun = try makeDevice("jieun")
    }

    override func tearDown() {
        server = nil
        shared = nil
        minjun = nil
        jieun = nil
        super.tearDown()
    }

    func makeDevice(_ uid: String) throws -> TogetherTestDevice {
        try TogetherTestDevice(uid: uid, server: server, shared: shared, clock: start)
    }

    func tick(_ seconds: TimeInterval = 60) {
        minjun.device.tick(seconds)
        jieun.device.tick(seconds)
    }

    /// 민준의 "제주에서 한 달 살기"(단계 2개, 하나는 체크)와 다른 싶 하나
    func signInBoth() async throws {
        await minjun.signIn()
        await jieun.signIn()
        _ = try minjun.device.repository.addWish(Wish(
            id: "w1",
            emoji: "🌴",
            category: .wantToGo,
            title: "제주에서 한 달 살기",
            endDate: endDate,
            notifications: [SeepNotification(id: "n1", type: .dayAgo, time: start)],
            steps: [
                WishStep(id: "s1", title: "숙소 고르기", isDone: true, order: 0),
                WishStep(id: "s2", title: "항공권 예약하기", order: 1)
            ],
            memo: "비밀 메모",
            photoFileName: "secret.jpg",
            futureLetter: "비밀 편지"
        )).get()
        _ = try minjun.device.repository.addWish(Wish(id: "other", category: .wantToDo, title: "혼자 싶")).get()
        await minjun.sync()
        tick()
    }

    @discardableResult
    func invite() async throws -> String {
        let url = try await minjun.manager.invite(wishId: "w1", name: "민준")
        return url.lastPathComponent
    }

    /// 초대하고 수락까지. 지은의 위시 id 를 돌려준다
    func startTogether() async throws -> String {
        try await signInBoth()
        let token = try await invite()
        tick()
        let wishId = try await jieun.manager.accept(token: token, name: "지은")
        await jieun.sync()
        tick()
        await minjun.sync()
        tick()
        return wishId
    }

    func sharedId(_ device: TogetherTestDevice, _ wishId: String) throws -> String {
        try XCTUnwrap(device.wish(wishId)?.together?.sharedWishId)
    }

    // MARK: - 도우미

    func assertThrows<T>(
        _ expected: TogetherError,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: () async throws -> T
    ) async {
        do {
            _ = try await operation()
            XCTFail("오류를 던져야 한다", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? TogetherError, expected, file: file, line: line)
        }
    }
}

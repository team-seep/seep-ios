import XCTest

@testable import seep_ios

/// 둘의 한마디 저장·동기화 (GH-223). 두 사람의 기기와 서버 대역으로 실제 저장소·엔진을 돌린다
final class TogetherNoteSyncTests: TogetherSyncTestCase {
    private var jieunWishId = ""
    private var sharedId = ""

    /// 둘 다 이룬 데까지. 민준의 위시는 "w1"
    private func startFinished() async throws {
        jieunWishId = try await startTogether()
        sharedId = try sharedId(minjun, "w1")
        try finish(minjun, "w1")
        try finish(jieun, jieunWishId)
        await syncBoth()
    }

    private func finish(_ device: TogetherTestDevice, _ wishId: String) throws {
        _ = try device.device.repository.finishWish(wish: XCTUnwrap(device.wish(wishId))).get()
    }

    private func syncBoth() async {
        tick()
        await minjun.sync()
        await jieun.sync()
        await minjun.sync()
        tick()
    }

    private func leaveMinjun(_ text: String = "바다가 좋았어") throws {
        try minjun.notes.leave(wishId: "w1", text: text).get()
    }

    private func leaveJieun(_ text: String = "또 가고 싶어") throws {
        try jieun.notes.leave(wishId: jieunWishId, text: text).get()
    }

    private func notes(_ device: TogetherTestDevice, _ wishId: String? = nil) -> TogetherNotes? {
        device.wish(wishId ?? (device === minjun ? "w1" : jieunWishId))?.together?.notes
    }

    private func partnerText(_ device: TogetherTestDevice, author: String) throws -> String? {
        try device.device.database.snapshot().sharedNotes.first { $0.authorUid == author }?.text
    }

    private func serverNoteIds(alive: Bool = true) -> [String] {
        (server.documents[.sharedWishNote] ?? [:]).filter { !alive || $0.value.fields["deletedAt"]?.isNull == true }.keys.sorted()
    }

    // MARK: TC-4

    func test_GH223_TC4_바꿔보기를끄고저장하면_소감만저장되고_사본은없다() async throws {
        // Given
        try await startFinished()

        // When
        _ = try minjun.device.repository.updateFinishNote(wishId: "w1", note: "나만 볼 소감", feeling: nil).get()
        await syncBoth()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.finishNote, "나만 볼 소감")
        XCTAssertEqual(notes(minjun), TogetherNotes())
        XCTAssertEqual(notes(jieun), TogetherNotes())
        XCTAssertTrue(server.documents[.sharedWishNote, default: [:]].isEmpty)
        XCTAssertTrue(server.noteTexts.isEmpty)
    }

    // MARK: TC-5

    func test_GH223_TC5_남기면_표시와글이하나씩올라가고_다른기록은들어가지않는다() async throws {
        // Given
        try await startFinished()
        _ = try minjun.device.repository.updateFinishNote(wishId: "w1", note: "바다가 좋았어", feeling: .allCases[0]).get()

        // When
        try leaveMinjun()
        await minjun.sync(.localChange)

        // Then
        XCTAssertEqual(serverNoteIds(), ["\(sharedId)_minjun"])
        XCTAssertEqual(server.noteTexts, ["\(sharedId)_minjun": "바다가 좋았어"])
        let marker = try XCTUnwrap(server.documents[.sharedWishNote]?["\(sharedId)_minjun"])
        XCTAssertEqual(Set(marker.fields.keys), ["sharedWishId", "authorUid", "updatedAt", "deletedAt"])
        XCTAssertEqual(marker.memberUids, ["minjun", "jieun"])
        XCTAssertEqual(minjun.wish("w1")?.finishNote, "바다가 좋았어")
    }

    // MARK: TC-7

    func test_GH223_TC7_상대만남기면_잠겨있고_로컬DB에도글이없다() async throws {
        // Given
        try await startFinished()

        // When
        try leaveJieun()
        await jieun.sync(.localChange)
        let report = await minjun.sync()

        // Then
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: nil, partner: .locked))
        XCTAssertEqual(try minjun.device.database.snapshot().sharedNotes.count, 1)
        XCTAssertNil(try partnerText(minjun, author: "jieun"))
        XCTAssertEqual(TogetherNewsToast(news: report.news)?.message, "지은님이 한마디를 남겼어요")
        // 상대 것은 내가 올리지 않는다
        XCTAssertFalse(minjun.device.outboxTables().contains("sharedWishNote"))
    }

    // MARK: TC-8

    func test_GH223_TC8_상대가이미남겼으면_내가남기고올리자마자열린다() async throws {
        // Given
        try await startFinished()
        try leaveJieun()
        await syncBoth()

        // When
        try leaveMinjun()
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: "바다가 좋았어", partner: .locked))
        let report = await minjun.sync(.localChange)

        // Then
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: "바다가 좋았어", partner: .opened("또 가고 싶어")))
        XCTAssertEqual(report.changedWishIds, ["w1"])
        XCTAssertTrue(report.news.isEmpty)
    }

    // MARK: TC-9

    func test_GH223_TC9_나만남겼을때_상대가남긴뒤앱을열면_열리고토스트가한번뜬다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()
        await syncBoth()
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: "바다가 좋았어", partner: .none))

        // When
        try leaveJieun()
        await jieun.sync(.localChange)
        let report = await minjun.sync(.launch)

        // Then
        XCTAssertEqual(notes(minjun)?.partner, .opened("또 가고 싶어"))
        let toast = try XCTUnwrap(TogetherNewsToast(news: report.news))
        XCTAssertEqual(toast.message, "지은님의 한마디가 열렸어요")
        XCTAssertEqual(toast.wishId, "w1")
        let again = await minjun.sync()
        XCTAssertTrue(again.news.isEmpty)
    }

    func test_GH223_TC9_글읽기만실패하면_잠긴채로있다가_다음에열린다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()
        try leaveJieun()
        await jieun.sync(.localChange)
        minjun.device.remote.failTextFetch = true

        // When
        let failed = await minjun.sync()
        XCTAssertNil(failed.failedStage)
        XCTAssertEqual(notes(minjun)?.partner, .locked)
        minjun.device.remote.failTextFetch = false
        let report = await minjun.sync()

        // Then
        XCTAssertEqual(notes(minjun)?.partner, .opened("또 가고 싶어"))
        XCTAssertEqual(TogetherNewsToast(news: report.news)?.message, "지은님의 한마디가 열렸어요")
    }

    // MARK: TC-10

    func test_GH223_TC10_오프라인에서남기면_바로보이고_연결되면올라간뒤열린다() async throws {
        // Given
        try await startFinished()
        try leaveJieun()
        await syncBoth()
        minjun.device.remote.isOffline = true

        // When
        try leaveMinjun()
        await minjun.sync()

        // Then
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: "바다가 좋았어", partner: .locked))
        XCTAssertNil(server.noteTexts["\(sharedId)_minjun"])

        minjun.device.remote.isOffline = false
        await minjun.sync()
        XCTAssertEqual(server.noteTexts["\(sharedId)_minjun"], "바다가 좋았어")
        XCTAssertEqual(notes(minjun)?.partner, .opened("또 가고 싶어"))
    }

    // MARK: TC-11

    func test_GH223_TC11_거두면_서버글이없어지고_두기기모두잠긴다_다시남기면열린다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()
        try leaveJieun()
        await syncBoth()
        XCTAssertEqual(notes(jieun)?.partner, .opened("바다가 좋았어"))

        // When
        try minjun.notes.withdraw(wishId: "w1").get()

        // Then: 내 화면은 바로 잠기고 글도 이 기기에서 지워진다
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: nil, partner: .locked))
        XCTAssertNil(try partnerText(minjun, author: "jieun"))
        await syncBoth()
        XCTAssertEqual(server.noteTexts, ["\(sharedId)_jieun": "또 가고 싶어"])
        XCTAssertEqual(serverNoteIds(), ["\(sharedId)_jieun"])
        XCTAssertNotNil(server.documents[.sharedWishNote]?["\(sharedId)_minjun"]?.purgeAt)
        XCTAssertEqual(notes(jieun), TogetherNotes(mine: "또 가고 싶어", partner: .none))
        XCTAssertNil(try partnerText(jieun, author: "minjun"))
        XCTAssertEqual(minjun.wish("w1")?.finishNote, "바다가 좋았어")

        // When: 다시 남긴다
        try leaveMinjun("다시 적어 봤어")
        await syncBoth()

        // Then
        XCTAssertEqual(notes(minjun)?.partner, .opened("또 가고 싶어"))
        XCTAssertEqual(notes(jieun)?.partner, .opened("다시 적어 봤어"))
    }

    func test_GH223_TC11_상대가거두고다시남긴것을_한번에받아도_새글이보인다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()
        try leaveJieun()
        await syncBoth()

        // When
        try jieun.notes.withdraw(wishId: jieunWishId).get()
        try leaveJieun("고쳐 적었어")
        await jieun.sync()
        await minjun.sync()

        // Then
        XCTAssertEqual(notes(minjun)?.partner, .opened("고쳐 적었어"))
    }

    func test_GH223_TC11_이미남겼으면_다시남겨도_글과소감이바뀌지않는다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()

        // When
        try leaveMinjun("다른 글")

        // Then
        XCTAssertEqual(notes(minjun)?.mine, "바다가 좋았어")
        XCTAssertEqual(minjun.wish("w1")?.finishNote, "바다가 좋았어")
    }

    // MARK: TC-12

    func test_GH223_TC12_완료를취소하면_한마디도거둬진다() async throws {
        // Given: 지은이 먼저 이뤄 사본의 이룬 사람은 민준이 아닐 수 있다. 둘 다 거둬져야 한다
        try await startFinished()
        try leaveMinjun()
        try leaveJieun()
        await syncBoth()

        // When
        _ = try minjun.device.repository.cancelFinish(wishId: "w1").get()
        _ = try jieun.device.repository.cancelFinish(wishId: jieunWishId).get()
        await syncBoth()

        // Then
        XCTAssertEqual(notes(minjun), TogetherNotes())
        XCTAssertEqual(notes(jieun), TogetherNotes())
        XCTAssertTrue(server.noteTexts.isEmpty)
        XCTAssertTrue(serverNoteIds().isEmpty)
    }

    func test_GH223_TC12_위젯에서완료를취소해도_한마디가거둬진다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()
        await minjun.sync()
        let widget = WidgetCheckRepositoryImpl(
            database: minjun.device.database,
            store: WidgetCheckStore(userDefaults: UserDefaults(suiteName: "test.together.note.widget")),
            now: { self.minjun.device.clock }
        )

        // When
        _ = try widget.unfinishWish(wishId: "w1").get()
        await minjun.sync()

        // Then
        XCTAssertTrue(server.noteTexts.isEmpty)
    }

    func test_GH223_TC12_로그아웃한동안완료를취소하면_다시로그인할때거둬진다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()
        await syncBoth()
        await minjun.device.engine.endSession(unbindDevice: false, flushPending: true)
        XCTAssertNil(minjun.wish("w1")?.together)
        XCTAssertTrue(try minjun.device.database.snapshot().sharedNotes.isEmpty)

        // When
        _ = try minjun.device.repository.cancelFinish(wishId: "w1").get()
        tick()
        await minjun.signIn()
        await minjun.sync()

        // Then
        XCTAssertTrue(server.noteTexts.isEmpty)
        XCTAssertEqual(notes(minjun), TogetherNotes())
    }

    func test_GH223_TC12_못올린거두기와남기기는_로그아웃해도다시로그인하면올라간다() async throws {
        // Given: 민준은 거둔 것, 지은은 남긴 것을 못 올렸다
        try await startFinished()
        try leaveMinjun()
        await syncBoth()
        minjun.device.remote.isOffline = true
        jieun.device.remote.isOffline = true
        try minjun.notes.withdraw(wishId: "w1").get()
        try leaveJieun()
        for device in [minjun, jieun] { await device?.device.engine.endSession(unbindDevice: false, flushPending: true) }

        // When
        minjun.device.remote.isOffline = false
        jieun.device.remote.isOffline = false
        tick()
        await minjun.signIn()
        await jieun.signIn()
        await syncBoth()

        // Then
        XCTAssertEqual(server.noteTexts, ["\(sharedId)_jieun": "또 가고 싶어"])
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: nil, partner: .locked))
        XCTAssertEqual(notes(jieun), TogetherNotes(mine: "또 가고 싶어", partner: .none))
    }

    func test_GH223_TC12_거두고다시남긴것을못올리고로그아웃해도_다시로그인하면새글로바뀐다() async throws {
        // Given: 서버에는 첫 글이 있다
        try await startFinished()
        try leaveMinjun()
        await syncBoth()
        minjun.device.remote.isOffline = true
        try minjun.notes.withdraw(wishId: "w1").get()
        try leaveMinjun("다시 적어 봤어")
        await minjun.device.engine.endSession(unbindDevice: false, flushPending: true)

        // When
        minjun.device.remote.isOffline = false
        tick()
        await minjun.signIn()
        await minjun.sync()

        // Then
        XCTAssertEqual(server.noteTexts, ["\(sharedId)_minjun": "다시 적어 봤어"])
        XCTAssertEqual(notes(minjun)?.mine, "다시 적어 봤어")
    }

    func test_GH223_TC12_완료취소를못올리고로그아웃해도_다시로그인하면거둬지고이룬표시도지워진다() async throws {
        // Given: 민준만 이뤘고 한마디까지 올라갔다
        _ = try await startTogether()
        sharedId = try sharedId(minjun, "w1")
        try finish(minjun, "w1")
        try leaveMinjun()
        await syncBoth()
        XCTAssertEqual(server.documents[.sharedWish]?[sharedId]?.fields["finishedByUid"]?.stringValue, "minjun")

        // When: 오프라인에서 취소하고 바로 로그아웃한다
        minjun.device.remote.isOffline = true
        _ = try minjun.device.repository.cancelFinish(wishId: "w1").get()
        await minjun.device.engine.endSession(unbindDevice: false, flushPending: true)
        minjun.device.remote.isOffline = false
        tick()
        await minjun.signIn()
        await minjun.sync()

        // Then
        XCTAssertTrue(server.noteTexts.isEmpty)
        XCTAssertNil(server.documents[.sharedWish]?[sharedId]?.fields["finishedByUid"]?.stringValue)
        XCTAssertEqual(minjun.wish("w1")?.isSuccess, false)
    }

    func test_GH223_TC12_이룬것을모르고로그아웃한기기가_다시로그인해도_한마디를거두지않는다() async throws {
        // Given: 다른 기기는 이루기 전에 로그아웃했다
        jieunWishId = try await startTogether()
        sharedId = try sharedId(minjun, "w1")
        let other = try makeDevice("minjun")
        other.device.clock = minjun.device.clock
        await other.signIn()
        await other.device.engine.endSession(unbindDevice: false, flushPending: true)
        tick()
        try finish(minjun, "w1")
        try leaveMinjun()
        await syncBoth()

        // When
        other.device.clock = minjun.device.clock
        await other.signIn()
        await other.sync()
        await syncBoth()

        // Then
        XCTAssertEqual(server.noteTexts, ["\(sharedId)_minjun": "바다가 좋았어"])
        XCTAssertEqual(notes(minjun)?.mine, "바다가 좋았어")
        XCTAssertEqual(server.documents[.sharedWish]?[sharedId]?.fields["finishedByUid"]?.stringValue, "minjun")
    }

    func test_GH223_TC12_한마디를모르는다른기기에서취소해도_남긴기기가거둔다() async throws {
        // Given
        try await startFinished()
        let other = try makeDevice("minjun")
        other.device.clock = minjun.device.clock
        await other.signIn()
        try leaveMinjun()
        await syncBoth()

        // When: 다른 기기는 아직 받지 않았다
        other.device.clock = minjun.device.clock
        _ = try other.device.repository.cancelFinish(wishId: "w1").get()
        await other.sync()
        XCTAssertFalse(server.noteTexts.isEmpty)
        await syncBoth()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.isSuccess, false)
        XCTAssertTrue(server.noteTexts.isEmpty)
        XCTAssertEqual(notes(minjun), TogetherNotes())
    }

    // MARK: TC-13

    func test_GH223_TC13_상대가나간줄모르고남기면_다시올리기를되풀이하지않는다() async throws {
        // Given: 상대의 잠긴 표시를 받은 뒤 상대가 나갔다
        try await startFinished()
        try leaveJieun()
        await syncBoth()
        try await jieun.manager.leave(sharedWishId: sharedId, blocksPartner: false)
        server.purgeNotes(sharedWishId: sharedId)

        // When: 앱을 켠 채로 남긴다
        try leaveMinjun()
        await minjun.sync(.localChange)

        // Then
        let status = await minjun.device.engine.status()
        XCTAssertEqual(status.pendingCount, 0)
        XCTAssertTrue(server.noteTexts.isEmpty)
        await minjun.sync()
        XCTAssertEqual(notes(minjun) ?? TogetherNotes(), TogetherNotes())
    }

    func test_GH223_TC13_그만같이하면_두기기에서지워지고_소감은남고_새상대에게안보인다() async throws {
        // Given
        try await startFinished()
        try leaveMinjun()
        try leaveJieun()
        await syncBoth()

        // When: 지은이 나가고, 민준이 소식을 받기 전에 다른 사람이 들어온다
        try await jieun.manager.leave(sharedWishId: sharedId, blocksPartner: false)
        XCTAssertTrue(serverNoteIds(alive: false).isEmpty)
        XCTAssertTrue(server.noteTexts.isEmpty)
        server.setMembers(["minjun", "seoyeon"], names: ["minjun": "민준", "seoyeon": "서연"], leftAt: nil, sharedWishId: sharedId)
        await syncBoth()

        // Then
        XCTAssertEqual(minjun.wish("w1")?.finishNote, "바다가 좋았어")
        XCTAssertEqual(jieun.wish(jieunWishId)?.finishNote, "또 가고 싶어")
        XCTAssertNil(jieun.wish(jieunWishId)?.together)
        XCTAssertEqual(minjun.wish("w1")?.together?.partnerName, "서연")
        XCTAssertEqual(notes(minjun), TogetherNotes())
        XCTAssertTrue(try minjun.device.database.snapshot().sharedNotes.isEmpty)
        XCTAssertTrue(try jieun.device.database.snapshot().sharedNotes.isEmpty)
        XCTAssertTrue(server.noteTexts.isEmpty)
    }

    func test_GH223_TC13_상대가바뀐줄모르고남겨도_새상대에게는올라가지않는다() async throws {
        // Given
        try await startFinished()
        try await jieun.manager.leave(sharedWishId: sharedId, blocksPartner: false)
        server.setMembers(["minjun", "seoyeon"], names: ["minjun": "민준", "seoyeon": "서연"], leftAt: nil, sharedWishId: sharedId)

        // When
        try leaveMinjun("지은에게만 하는 말")
        await syncBoth()

        // Then
        XCTAssertTrue(server.noteTexts.isEmpty)
        XCTAssertEqual(notes(minjun), TogetherNotes())
        XCTAssertEqual(minjun.wish("w1")?.finishNote, "지은에게만 하는 말")
    }

    func test_GH223_TC13_같은상대가나갔다다시들어와도_둘다남기면열린다() async throws {
        // Given: 민준이 모르는 사이 지은이 나갔다 다시 들어왔다. 서버에는 민준의 글이 없다
        try await startFinished()
        try leaveMinjun()
        await syncBoth()
        server.purgeNotes(sharedWishId: sharedId)

        // When
        try leaveJieun()
        await jieun.sync()
        await minjun.sync()
        await syncBoth()

        // Then
        XCTAssertEqual(notes(minjun)?.partner, .opened("또 가고 싶어"))
        XCTAssertEqual(notes(jieun)?.partner, .opened("바다가 좋았어"))
    }

    // MARK: TC-18

    func test_GH223_TC18_내다른기기에서도_같은상태로보이고_거두기도전해진다() async throws {
        // Given
        try await startFinished()
        try leaveJieun()
        await syncBoth()
        let other = try makeDevice("minjun")
        other.device.clock = minjun.device.clock
        await other.signIn()
        XCTAssertEqual(notes(other, "w1"), TogetherNotes(mine: nil, partner: .locked))

        // When
        try leaveMinjun()
        await minjun.sync()
        await other.sync()

        // Then
        XCTAssertEqual(notes(other, "w1"), TogetherNotes(mine: "바다가 좋았어", partner: .opened("또 가고 싶어")))
        XCTAssertEqual(try partnerText(other, author: "minjun"), "바다가 좋았어")

        // When: 다른 기기에서 거둔다
        tick()
        other.device.clock = minjun.device.clock
        try other.notes.withdraw(wishId: "w1").get()
        await other.sync()
        await minjun.sync()

        // Then
        XCTAssertEqual(notes(minjun), TogetherNotes(mine: nil, partner: .locked))
        XCTAssertNil(try partnerText(minjun, author: "jieun"))
    }

    // MARK: TC-19

    func test_GH223_TC19_비회원이소감을저장하면_로컬에만남고_사본이없다() throws {
        // Given
        _ = try minjun.device.repository.addWish(Wish(id: "solo", category: .wantToDo, title: "혼자 싶")).get()
        try finish(minjun, "solo")

        // When
        try minjun.notes.leave(wishId: "solo", text: "뿌듯해요").get()

        // Then
        XCTAssertEqual(minjun.wish("solo")?.finishNote, "뿌듯해요")
        XCTAssertNil(minjun.wish("solo")?.together)
        XCTAssertTrue(try minjun.device.database.snapshot().sharedNotes.isEmpty)
    }

    // MARK: TC-20

    func test_GH223_TC20_v24DB를올리면_싶과소감과같이이루기연결이그대로다() throws {
        // Given: 2.14.0 기기(v24)
        let database = try AppDatabase.makeInMemory(migratedUpTo: "v24", seedSQL: [
            "INSERT INTO syncState (key, value) VALUES ('uid', 'minjun')",
            """
            INSERT INTO wish (id, category, title, hashtag, isSuccess, finishNote, sharedWishId, createdAt, updatedAt)
            VALUES ('w1', 'category_want_to_go', '제주', '', 1, '좋았어', 'c1', 100, 10)
            """,
            """
            INSERT INTO sharedWish (id, memberUids, memberNames, title, category, updatedAt)
            VALUES ('c1', '["minjun","jieun"]', '{"minjun":"민준","jieun":"지은"}', '제주', 'category_want_to_go', 10)
            """,
            "INSERT INTO sharedWishStep (id, sharedWishId, title, isDone, \"order\", updatedAt) VALUES ('p1', 'c1', '항공권', 1, 0, 10)"
        ])

        // When
        try database.migrateToLatest()

        // Then
        let wish = try XCTUnwrap(WishRepositoryImpl(database: database).fetchWish(id: "w1"))
        XCTAssertEqual(wish.finishNote, "좋았어")
        XCTAssertEqual(wish.together?.partnerName, "지은")
        XCTAssertEqual(wish.steps.map(\.title), ["항공권"])
        XCTAssertEqual(wish.together?.notes, TogetherNotes())
        try TogetherNoteRepositoryImpl(database: database).leave(wishId: "w1", text: "좋았어").get()
        XCTAssertEqual(try database.snapshot().sharedNotes.map(\.id), ["c1_minjun"])
    }
}

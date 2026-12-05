import XCTest

@testable import seep_ios

// MARK: GH-170 TC11

extension SyncEngineTests {
    func test_GH170_TC11_A에서장소지역이채워지고동기화하면_B의위시지역이같고_B도장첩에서같은지역에보인다() async throws {
        // Given: 같은 계정의 A·B, A에 지역이 빈 도장(마이그레이션 전 데이터)
        await signInBoth()
        let place = WishPlace(name: "성산일출봉", address: "제주 서귀포시", latitude: 33.458, longitude: 126.942)
        let wish = try deviceA.repository.addWish(Wish(id: "w1", emoji: "🌅", category: .wantToGo, title: "일출", place: place)).get()
        _ = try deviceA.repository.finishWish(wish: wish).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.place?.region, "")

        // When: A 도장첩이 역지오코딩으로 채우고 동기화
        deviceA.tick(60)
        _ = try deviceA.repository.updatePlaceRegions(["w1": "제주"]).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(server.documents[.wish]?["w1"]?.fields["placeRegion"], .text("제주"))
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.place?.region, "제주")
        let regions = VisitedStampBook.regions(VisitedStampBook.stamps(from: deviceB.repository.fetchAllFinishedWishes()))
        XCTAssertEqual(regions.map(\.name), ["제주"])
    }

    func test_GH170_TC11_A에서지역이있는장소를붙이고동기화하면_B에도같은지역이다() async throws {
        // Given
        await signInBoth()
        _ = try deviceA.repository.addWish(Wish(id: "w1", category: .wantToGo, title: "도쿄")).get()

        // When
        deviceA.tick(60)
        let tokyo = WishPlace(name: "도쿄타워", address: "도쿄", latitude: 35.65, longitude: 139.74, region: "일본")
        _ = try deviceA.repository.updatePlace(wishId: "w1", place: tokyo).get()
        await deviceA.engine.sync(trigger: .manual)
        await deviceB.engine.sync(trigger: .manual)

        // Then
        XCTAssertEqual(deviceB.repository.fetchWish(id: "w1")?.place?.region, "일본")
    }
}

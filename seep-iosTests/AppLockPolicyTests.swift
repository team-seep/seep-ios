import XCTest

@testable import seep_ios

/// 백그라운드 복귀 시 잠금 판정 (GH-46 R-5, R-9)
final class AppLockPolicyTests: XCTestCase {
    private let backgroundAt = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: GH-46 TC5

    func test_GH46_TC5_잠금켜짐_백그라운드60초안에복귀하면_잠그지않는다() {
        // Given
        for elapsed in [30, 59.9] {
            // When
            let now = backgroundAt.addingTimeInterval(elapsed)
            let shouldLock = AppLockPolicy.shouldLock(lastBackgroundAt: backgroundAt, now: now, isEnabled: true)

            // Then
            XCTAssertFalse(shouldLock, "\(elapsed)초")
        }
    }

    // MARK: GH-46 TC6

    func test_GH46_TC6_잠금켜짐_백그라운드60초이상이거나_경과가음수면_잠근다() {
        // Given: 정확히 60초, 61초, 기기 시간을 1시간 되돌린 경우
        for elapsed in [60.0, 61, -3600] {
            // When
            let now = backgroundAt.addingTimeInterval(elapsed)
            let shouldLock = AppLockPolicy.shouldLock(lastBackgroundAt: backgroundAt, now: now, isEnabled: true)

            // Then
            XCTAssertTrue(shouldLock, "\(elapsed)초")
        }
    }

    func test_GH46_TC6_잠금켜짐_백그라운드기록이없으면_잠근다() {
        // Given
        let now = backgroundAt

        // When
        let shouldLock = AppLockPolicy.shouldLock(lastBackgroundAt: nil, now: now, isEnabled: true)

        // Then
        XCTAssertTrue(shouldLock)
    }

    // MARK: GH-46 TC8

    func test_GH46_TC8_잠금꺼짐_오래떠났다와도_잠그지않는다() {
        // Given
        let now = backgroundAt.addingTimeInterval(3600)

        // When
        let shouldLock = AppLockPolicy.shouldLock(lastBackgroundAt: backgroundAt, now: now, isEnabled: false)

        // Then
        XCTAssertFalse(shouldLock)
    }
}

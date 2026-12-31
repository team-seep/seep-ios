// swiftlint:disable file_length - 스키마·마이그레이션은 이 한 파일에서 정한다(배포된 마이그레이션은 고치지 않고 늘어나기만 한다, R4)
import Foundation
import os
import SQLite3

import GRDB

/// 앱·위젯이 같이 여는 App Group SQLite (GH-79 R-10). 스키마·마이그레이션은 이 한 곳에서 정한다.
/// 동기화 대비 규칙: PK 는 UUID 문자열, 모든 테이블에 `updatedAt`·`deletedAt`, PK 외 UNIQUE 없음, 하위 테이블은 `wishId`만 참조 (R-3~R-8).
// swiftlint:disable:next type_body_length - 모든 마이그레이션을 등록 순서대로 한 migrator 에 둔다(R4)
final class AppDatabase {
    static let appGroupIdentifier = "group.macgongmon.seep-ios"

    /// 앱·위젯 공용 DB. 열지 못하면 nil 이고, Repository 는 `.noDatabase`를 돌려준다
    static let shared: AppDatabase? = openShared()

    /// 마지막 1회 이전에서 난 오류. 앱이 `db_migration` 실패 이벤트로 보낸다 (R-22)
    private(set) static var sharedLegacyImportError: Error?

    let writer: any DatabaseWriter

    private static let logger = Logger(subsystem: "macgongmon.seep-ios", category: "AppDatabase")

    /// 마이그레이션까지 끝낸 DB 를 감싼다. 테스트는 `DatabaseQueue()`(메모리)를 넘긴다
    init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    /// 테스트·미리보기용 메모리 DB
    static func makeInMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue())
    }

    /// 테스트용: 예전 출시 상태(마이그레이션 `identifier`까지만 돈) 메모리 DB. `migrateToLatest()`로 마저 올린다
    static func makeInMemory(migratedUpTo identifier: String) throws -> AppDatabase {
        try AppDatabase(DatabaseQueue(), upTo: identifier)
    }

    private init(_ writer: any DatabaseWriter, upTo identifier: String) throws {
        self.writer = writer
        try Self.migrator.migrate(writer, upTo: identifier)
    }

    /// 앱을 새 버전으로 올렸을 때처럼 남은 마이그레이션을 돌린다
    func migrateToLatest() throws {
        try Self.migrator.migrate(writer)
    }

    // MARK: - 스키마

    // 배포된 마이그레이션은 고치지 않고 새로 추가한다 (RULES R4, scripts/check-db-schema.sh)
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1") { db in
            try db.create(table: WishRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("category", .text).notNull()
                table.column("emoji", .text).notNull().defaults(to: "")
                table.column("title", .text).notNull().defaults(to: "")
                table.column("date", .double)
                table.column("finishDate", .double)
                table.column("targetAmount", .integer).notNull().defaults(to: 0)
                table.column("memo", .text).notNull().defaults(to: "")
                table.column("hashtag", .text).notNull().defaults(to: "")
                table.column("isSuccess", .boolean).notNull().defaults(to: false)
                table.column("finishNote", .text).notNull().defaults(to: "")
                table.column("pinnedAt", .double)
                table.column("link", .text).notNull().defaults(to: "")
                table.column("lastCheckedAt", .double)
                table.column("placeName", .text).notNull().defaults(to: "")
                table.column("placeAddress", .text).notNull().defaults(to: "")
                table.column("latitude", .double).notNull().defaults(to: 0)
                table.column("longitude", .double).notNull().defaults(to: 0)
                table.column("photoFileName", .text).notNull().defaults(to: "")
                table.column("createdAt", .double).notNull()
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            // 정렬·필터용 일반 인덱스. UNIQUE 는 두지 않는다 (R-7)
            for column in ["category", "isSuccess", "finishDate", "pinnedAt", "date", "deletedAt"] {
                try db.create(index: "wish_on_\(column)", on: WishRecord.databaseTableName, columns: [column])
            }

            try db.create(table: WishStepRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.belongsTo("wish", onDelete: .cascade).notNull()
                table.column("title", .text).notNull().defaults(to: "")
                table.column("isDone", .boolean).notNull().defaults(to: false)
                table.column("order", .integer).notNull().defaults(to: 0)
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }

            try db.create(table: WishSavingRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.belongsTo("wish", onDelete: .cascade).notNull()
                table.column("amount", .integer).notNull().defaults(to: 0)
                table.column("createdAt", .double).notNull()
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }

            try db.create(table: WishNotificationRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.belongsTo("wish", onDelete: .cascade).notNull()
                table.column("type", .text).notNull()
                table.column("time", .double).notNull()
                table.column("order", .integer).notNull().defaults(to: 0)
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }

            // 이 기기에만 있는 값(1회 이전 표시 등). 동기화 대상이 아니다
            try db.create(table: "appMetadata") { table in
                table.primaryKey("key", .text)
                table.column("value", .text).notNull()
            }
        }

        // GH-61: "미래의 나에게" 편지. 기존 위시는 편지 없음
        migrator.registerMigration("v2") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "futureLetter", .text).notNull().defaults(to: "")
                table.add(column: "futureLetterSealedAt", .double)
            }
        }

        // GH-73: "내가 정한 순서". 기존 위시는 카테고리마다 최근 생성순(1, 2, 3 …)으로 채운다
        migrator.registerMigration("v3") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "manualOrder", .double).notNull().defaults(to: 0)
            }
            try db.execute(sql: """
                UPDATE wish SET manualOrder = (
                    SELECT ranked.position FROM (
                        SELECT id, ROW_NUMBER() OVER (PARTITION BY category ORDER BY createdAt DESC) AS position FROM wish
                    ) AS ranked
                    WHERE ranked.id = wish.id
                )
                """)
        }

        // GH-84: 싶 잇기. 기존 위시는 앞 위시 없음
        migrator.registerMigration("v4") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "previousWishId", .text)
            }
            try db.create(index: "wish_on_previousWishId", on: WishRecord.databaseTableName, columns: ["previousWishId"])
        }

        // GH-95: 싶 일지. 동기화 대비로 wishId 에 FK 를 두지 않고 일반 인덱스만 둔다. 기존 위시는 일지 0개
        migrator.registerMigration("v5") { db in
            try db.create(table: WishJournalRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("wishId", .text).notNull()
                table.column("text", .text).notNull().defaults(to: "")
                table.column("createdAt", .double).notNull()
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            try db.create(index: "wishJournal_on_wishId", on: WishJournalRecord.databaseTableName, columns: ["wishId"])
        }

        // GH-103: 위시마다 통화. 예전 위시·저금 기록은 모두 원화였다
        migrator.registerMigration("v6") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "currency", .text).notNull().defaults(to: "KRW")
            }
        }

        // GH-136: 위시마다 태그 여러 개. 일지처럼 wishId 에 FK 없이 일반 인덱스만 둔다.
        // 기존 위시의 해시태그 하나를 첫 태그로 옮긴다. 지운 위시의 태그도 같은 삭제 표시로 옮겨 동기화 때 어긋나지 않게 한다.
        // v7·v8 은 GH-93(동기화, PR #127)이 개발 빌드에서 먼저 썼다. 같은 이름이면 그 빌드를 깔았던 기기에서 이 마이그레이션이 건너뛰어지므로 v9 로 둔다
        migrator.registerMigration("v9") { db in
            try db.create(table: WishTagRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("wishId", .text).notNull()
                table.column("name", .text).notNull().defaults(to: "")
                table.column("order", .integer).notNull().defaults(to: 0)
                table.column("createdAt", .double).notNull()
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            try db.create(index: "wishTag_on_wishId", on: WishTagRecord.databaseTableName, columns: ["wishId"])

            let rows = try Row.fetchAll(db, sql: "SELECT id, hashtag, updatedAt, deletedAt FROM wish WHERE TRIM(hashtag) != ''")
            for row in rows {
                let updatedAt = Date(timeIntervalSinceReferenceDate: row["updatedAt"])
                var tag = WishTagRecord(name: row["hashtag"], wishId: row["id"], order: 0, now: updatedAt)
                tag.deletedAt = (row["deletedAt"] as Double?).map(Date.init(timeIntervalSinceReferenceDate:))
                try tag.insert(db)
            }
        }

        // v7·v8(GH-93)은 v9(GH-136)보다 늦게 출시되어 뒤에 등록한다. GRDB는 등록 순서대로 안 돈 마이그레이션을 모두 돌리므로
        // 2.8.0 기기(v9까지)는 v7·v8을, GH-93 개발 빌드 기기(v8까지)는 v9를 마저 돈다
        // GH-93: 서버 동기화 큐. 이 기기 전용 테이블이라 updatedAt·deletedAt 규칙에서 뺀다(RULES R4 예외).
        // 앱·위젯·앱 인텐트 어느 경로로 쓰든 빠짐없이 잡으려고 트리거로 쌓는다. 줄을 지우는(DELETE) 쓰기는 이 기기만의 정리라 쌓지 않는다
        migrator.registerMigration("v7") { db in
            try db.execute(sql: """
                CREATE TABLE syncOutbox (
                  seq INTEGER PRIMARY KEY AUTOINCREMENT,
                  tableName TEXT NOT NULL,
                  rowId TEXT NOT NULL,
                  enqueuedAt DOUBLE NOT NULL
                )
                """)
            try db.create(index: "syncOutbox_on_row", on: "syncOutbox", columns: ["tableName", "rowId"])
            try db.create(table: "syncState") { table in
                table.primaryKey("key", .text)
                table.column("value", .text).notNull()
            }
            // 배포된 마이그레이션이 바뀌지 않게 목록을 여기 그대로 적는다
            for table in ["wish", "wishStep", "wishSaving", "wishNotification", "wishJournal"] {
                for event in ["INSERT", "UPDATE"] {
                    try db.execute(sql: """
                        CREATE TRIGGER \(table)_after_\(event.lowercased())_outbox AFTER \(event) ON \(table)
                        BEGIN
                          INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) VALUES ('\(table)', NEW.id, NEW.updatedAt);
                        END
                        """)
                }
            }
        }

        // GH-93 3단계: 사진 업로드 큐 (설계 §7). 이 기기 전용 테이블이라 updatedAt·deletedAt이 없다(R4 예외)
        migrator.registerMigration("v8") { db in
            try db.execute(sql: """
                CREATE TABLE photoOutbox (
                  fileName TEXT PRIMARY KEY NOT NULL,
                  enqueuedAt DOUBLE NOT NULL
                )
                """)
            // 어느 화면에서 붙였든(적기·상세·공유) 위시에 사진 이름이 생기면 큐에 넣는다
            for event in ["INSERT", "UPDATE OF photoFileName"] {
                let name = event == "INSERT" ? "insert" : "update"
                try db.execute(sql: """
                    CREATE TRIGGER wish_after_\(name)_photo_outbox AFTER \(event) ON wish
                    WHEN NEW.photoFileName <> ''
                    BEGIN
                      INSERT OR IGNORE INTO photoOutbox (fileName, enqueuedAt) VALUES (NEW.photoFileName, NEW.updatedAt);
                    END
                    """)
            }
        }

        // GH-93: 태그(GH-136, v9)도 동기화한다. v7 트리거 목록은 이미 개발 빌드에 배포되어 고치지 않고 여기서 더한다.
        // 이미 있는 태그도 큐에 넣는다. 로그인 전이면 처음 로그인할 때 큐를 비우고 전체를 올리므로 상관없다
        migrator.registerMigration("v10") { db in
            for event in ["INSERT", "UPDATE"] {
                try db.execute(sql: """
                    CREATE TRIGGER wishTag_after_\(event.lowercased())_outbox AFTER \(event) ON wishTag
                    BEGIN
                      INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) VALUES ('wishTag', NEW.id, NEW.updatedAt);
                    END
                    """)
            }
            try db.execute(sql: "INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) SELECT 'wishTag', id, updatedAt FROM wishTag")
        }

        // GH-146: 단계를 체크한 시각(잔디 집계용). 이미 체크된 단계의 지난 날짜는 추정하지 않고 nil 로 둔다 (R-7).
        // 동기화는 v7 트리거·`SELECT *` 매핑이 새 컬럼을 그대로 싣는다. updatedAt 을 건드리지 않아 기존 줄은 다시 올리지 않는다
        migrator.registerMigration("v11") { db in
            try db.alter(table: WishStepRecord.databaseTableName) { table in
                table.add(column: "doneAt", .double)
            }
        }

        // GH-143: '시작했어요' 시각. 기존 위시는 모두 시작 전(NULL). 기본값이 NULL 인 컬럼이라 구버전 앱과 섞여도
        // merge 쓰기가 이 필드를 지우지 않는다(설계 §6.4). wish 아웃박스 트리거가 새 컬럼도 그대로 실어 나른다.
        // "v11"은 같은 때 만든 GH-146(단계 doneAt)이 쓴다. GRDB 는 이름으로 적용 여부를 보고 안 돈 것만 등록 순서대로 돌리므로(v9→v7 처럼)
        // v11 이 아직 없어도, 나중에 v12 앞에 들어와도 그대로 동작한다
        migrator.registerMigration("v12") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "startedAt", .double)
            }
        }

        // GH-139: 이룬 순간 기대와 비교(worse/same/better). 기존 위시는 기록 없음("").
        // 기본값 있는 컬럼이라 구버전 앱과 섞여도 merge 쓰기가 이 필드를 지우지 않고(설계 §6.4), wish 아웃박스 트리거가 그대로 실어 나른다
        migrator.registerMigration("v13") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "finishFeeling", .text).notNull().defaults(to: "")
            }
        }

        // GH-118: 기한 종류(날짜 / 이번 달 안 / 올해 안 / 내년까지). 기존 위시는 날짜 기한("").
        // 기본값 있는 컬럼이라 구버전 앱과 섞여도 merge 쓰기가 이 필드를 지우지 않고(설계 §6.4), wish 아웃박스 트리거가 그대로 실어 나른다.
        // "v13"은 같은 때 만든 GH-139(기대 비교)가 쓴다. GRDB 는 이름으로 적용 여부를 보므로 등록 순서가 바뀌어도 그대로 동작한다
        migrator.registerMigration("v14") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "deadlineKind", .text).notNull().defaults(to: "")
            }
        }

        // GH-121: 적금 계획(주기·날·한 번 금액). 기존 위시는 모두 계획 없음("" / 0 / 0).
        // 기본값 있는 NOT NULL 컬럼이라 구버전 앱과 섞여도 merge 쓰기가 이 필드를 지우지 않는다(설계 §6.4).
        // wish 아웃박스 트리거·`SELECT *` 매핑이 새 컬럼도 그대로 실어 나르고, updatedAt 을 건드리지 않아 기존 줄은 다시 올리지 않는다.
        // v13·v14 는 같은 때 만든 GH-139(#158)·GH-118(#159)이 쓴다. GRDB 는 이름으로 적용 여부를 보고 안 돈 것만 등록 순서대로 돌린다
        migrator.registerMigration("v15") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "savingPlanCycle", .text).notNull().defaults(to: "")
                table.add(column: "savingPlanDay", .integer).notNull().defaults(to: 0)
                table.add(column: "savingPlanAmount", .integer).notNull().defaults(to: 0)
            }
        }

        // GH-126: "근처에 가면 알려줘요". 기존 위시는 모두 꺼짐. 기본값 있는 컬럼이라 구버전 앱과 섞여도 merge 쓰기가
        // 이 필드를 지우지 않고(설계 §6.4), wish 아웃박스 트리거가 새 컬럼도 그대로 실어 나른다.
        // v13~v15 는 같은 때 열린 PR(GH-139·GH-118·GH-121)이 쓴다. 이름이 겹치지 않게 v16 으로 두고, 등록 순서가 섞여도 GRDB 는 안 돈 것만 돈다
        migrator.registerMigration("v16") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "nearbyAlertOn", .boolean).notNull().defaults(to: false)
            }
        }

        // GH-122: 위시에 붙인 함께할 사람. 태그처럼 wishId 에 FK 없이 일반 인덱스만 둔다(다른 기기 줄이 위시보다 먼저 와도 들어가게).
        // personId 는 사람별 모아보기용 일반 인덱스(같은 사람이 여러 줄이라 UNIQUE 아님). linkedUid 는 친구 계정과 이을 빈 자리(R-12).
        // 처음부터 동기화한다 — v7 트리거 목록은 배포되어 고치지 않고 여기서 더한다(v10 과 같다). 새 테이블이라 큐에 넣을 기존 줄은 없다.
        // 이름이 v17 인 것: v13~v16 은 같은 때 열린 다른 PR(#158·#159·#162·#163)이 쓴다. 개발 빌드를 깐 기기에서 같은 이름이 건너뛰어지지 않게
        // 겹치지 않는 이름을 쓴다. GRDB 는 안 돈 것만 등록 순서대로 돌리므로 사이 번호가 비어도 된다
        migrator.registerMigration("v17") { db in
            try db.create(table: WishCompanionRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("wishId", .text).notNull()
                table.column("personId", .text).notNull()
                table.column("name", .text).notNull().defaults(to: "")
                table.column("linkedUid", .text)
                table.column("order", .integer).notNull().defaults(to: 0)
                table.column("createdAt", .double).notNull()
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            try db.create(index: "wishCompanion_on_wishId", on: WishCompanionRecord.databaseTableName, columns: ["wishId"])
            try db.create(index: "wishCompanion_on_personId", on: WishCompanionRecord.databaseTableName, columns: ["personId"])
            for event in ["INSERT", "UPDATE"] {
                try db.execute(sql: """
                    CREATE TRIGGER wishCompanion_after_\(event.lowercased())_outbox AFTER \(event) ON wishCompanion
                    BEGIN
                      INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) VALUES ('wishCompanion', NEW.id, NEW.updatedAt);
                    END
                    """)
            }
        }

        // GH-153: 이룬 날 사진. 기존 위시는 모두 없음(''). 기본값이 있어 구버전 앱과 섞여도 merge 쓰기가 이 필드를 지우지 않는다(설계 §6.4).
        // 문서는 wish 아웃박스 트리거가 새 컬럼도 실어 나른다. 사진 파일 업로드 큐는 v8 트리거가 photoFileName 만 보므로
        // 배포된 v8 을 고치지 않고 이 컬럼용 트리거를 여기서 더한다
        migrator.registerMigration("v18") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "finishPhotoFileName", .text).notNull().defaults(to: "")
            }
            for event in ["INSERT", "UPDATE OF finishPhotoFileName"] {
                let name = event == "INSERT" ? "insert" : "update"
                try db.execute(sql: """
                    CREATE TRIGGER wish_after_\(name)_finish_photo_outbox AFTER \(event) ON wish
                    WHEN NEW.finishPhotoFileName <> ''
                    BEGIN
                      INSERT OR IGNORE INTO photoOutbox (fileName, enqueuedAt) VALUES (NEW.finishPhotoFileName, NEW.updatedAt);
                    END
                    """)
            }
        }

        // GH-178: 새해 챌린지 소속(기존 위시 가져오기·챌린지에서 빼기). 기존 위시는 모두 기록 없음('' · NULL) — 기간 안에 만들었는지로만 센다.
        // 기본값 있는 컬럼이라 구버전 앱과 섞여도 merge 쓰기가 이 필드를 지우지 않고(설계 §6.4), wish 아웃박스 트리거(v7)가
        // 새 컬럼도 Firestore 위시 문서에 그대로 실어 나른다. firestore.rules 는 필드를 검사하지 않아 바꿀 것이 없다
        migrator.registerMigration("v19") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "challengeId", .text).notNull().defaults(to: "")
                table.add(column: "challengeState", .text).notNull().defaults(to: "")
                table.add(column: "challengeChangedAt", .double)
            }
        }

        // 지우지 않고 보내준 싶 (GH-132 R-1). 기존 위시는 모두 보내지 않은 상태다(TC-9).
        // 기본값 있는 컬럼이라 구버전 기기가 위시 문서를 고쳐 올려도 이 필드는 남는다 (설계 §6.4)
        migrator.registerMigration("v20") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "letGoAt", .double)
                table.add(column: "letGoReason", .text).notNull().defaults(to: "")
                table.add(column: "letGoNote", .text).notNull().defaults(to: "")
            }
        }

        // GH-170: 도장첩 지역 이름. 기존 위시는 모두 빈 값('') — 도장첩을 열 때 좌표로 역지오코딩해 채운다(R-6).
        // 기본값 있는 컬럼이라 구버전 앱과 섞여도 merge 쓰기가 이 필드를 지우지 않고(설계 §6.4), wish 아웃박스 트리거(v7)가
        // 새 컬럼도 Firestore 위시 문서(`wishes/{id}.placeRegion`)에 그대로 실어 나른다. firestore.rules 는 필드를 검사하지 않아 바꿀 것이 없다
        // v20 은 GH-132(보내주기)가 쓴다 — 개발 빌드·develop 머지 순서가 #187 → #188 이라 이 마이그레이션은 v21
        migrator.registerMigration("v21") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "placeRegion", .text).notNull().defaults(to: "")
            }
        }

        // GH-181: 예산 항목(가고·하고 싶은 것의 "얼마 들까?"). 위시 하나에 여러 줄, 합계가 목표 금액이 된다.
        // v17 함께할 사람과 같은 꼴: `wishId`만 참조(FK·UNIQUE 없음), 처음부터 동기화(`wishBudgetItems` 컬렉션) — v7 트리거 목록은
        // 배포되어 고치지 않고 여기서 더한다. 새 테이블이라 큐에 넣을 기존 줄은 없다.
        // 이름이 v22 인 것: v20 은 GH-132, v21 은 GH-170 이 이미 쓴다
        migrator.registerMigration("v22") { db in
            try db.create(table: WishBudgetItemRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("wishId", .text).notNull()
                table.column("title", .text).notNull().defaults(to: "")
                table.column("amount", .integer).notNull().defaults(to: 0)
                table.column("order", .integer).notNull().defaults(to: 0)
                table.column("createdAt", .double).notNull()
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            try db.create(index: "wishBudgetItem_on_wishId", on: WishBudgetItemRecord.databaseTableName, columns: ["wishId"])
            for event in ["INSERT", "UPDATE"] {
                try db.execute(sql: """
                    CREATE TRIGGER wishBudgetItem_after_\(event.lowercased())_outbox AFTER \(event) ON wishBudgetItem
                    BEGIN
                      INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) VALUES ('wishBudgetItem', NEW.id, NEW.updatedAt);
                    END
                    """)
            }
        }

        // GH-206: 사진 여러 장. 대표는 `photoFileName` 그대로, 나머지는 순서대로 줄바꿈으로 이어 한 컬럼에 둔다. 기존 위시는 모두 ''.
        // 기본값 있는 컬럼이라 구버전 앱과 섞여도 merge 쓰기가 이 필드를 지우지 않고(설계 §6.4), wish 아웃박스 트리거(v7)가
        // 새 컬럼도 Firestore 위시 문서에 그대로 실어 나른다. 사진 업로드 큐에는 목록에 새로 생긴 이름만 넣는다 —
        // 위시를 고칠 때마다 열 장을 다시 올리지 않게. 대표였다가 목록으로 온 이름은 v8 트리거가 이미 넣었다.
        // 이름에 따옴표 등이 있어 JSON 으로 못 읽는 값은 건너뛴다(트리거 오류로 위시 저장이 막히지 않게)
        migrator.registerMigration("v23") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "morePhotoFileNames", .text).notNull().defaults(to: "")
            }
            let json = "'[\"' || replace(NEW.morePhotoFileNames, char(10), '\",\"') || '\"]'"
            for event in ["INSERT", "UPDATE OF morePhotoFileNames"] {
                let isInsert = event == "INSERT"
                let isNew = isInsert ? "" : """
                     AND item.value <> OLD.photoFileName
                      AND instr(char(10) || OLD.morePhotoFileNames || char(10), char(10) || item.value || char(10)) = 0
                    """
                try db.execute(sql: """
                    CREATE TRIGGER wish_after_\(isInsert ? "insert" : "update")_more_photos_outbox AFTER \(event) ON wish
                    WHEN NEW.morePhotoFileNames <> '' AND json_valid(\(json))
                    BEGIN
                      INSERT OR IGNORE INTO photoOutbox (fileName, enqueuedAt)
                      SELECT item.value, NEW.updatedAt FROM json_each(\(json)) AS item
                      WHERE item.value <> ''\(isNew);
                    END
                    """)
            }
        }

        // GH-201: 같이 이루기. 둘이 같이 보는 부분만 공유 사본(`sharedWish`·`sharedWishStep`)에 두고 내 위시는 `sharedWishId`로 가리킨다.
        // 기존 위시는 모두 혼자 싶(NULL)이고 새 테이블은 비어 있다. FK·UNIQUE 를 두지 않는다(받는 순서가 정해져 있지 않다, R4).
        // v23 은 GH-206(사진 여러 장)이 쓴다
        migrator.registerMigration("v24") { db in
            try db.alter(table: WishRecord.databaseTableName) { table in
                table.add(column: "sharedWishId", .text)
            }
            try db.create(table: SharedWishRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("memberUids", .text).notNull().defaults(to: "[]")
                table.column("memberNames", .text).notNull().defaults(to: "{}")
                table.column("title", .text).notNull().defaults(to: "")
                table.column("emoji", .text).notNull().defaults(to: "")
                table.column("category", .text).notNull().defaults(to: "")
                table.column("date", .double)
                table.column("deadlineKind", .text).notNull().defaults(to: "")
                table.column("finishedByUid", .text)
                table.column("finishedAt", .double)
                table.column("leftAt", .double)
                table.column("leftName", .text).notNull().defaults(to: "")
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            try db.create(table: SharedWishStepRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("sharedWishId", .text).notNull()
                table.column("title", .text).notNull().defaults(to: "")
                table.column("isDone", .boolean).notNull().defaults(to: false)
                table.column("doneAt", .double)
                table.column("checkedByUid", .text)
                table.column("order", .integer).notNull().defaults(to: 0)
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            try db.create(
                index: "sharedWishStep_on_sharedWishId",
                on: SharedWishStepRecord.databaseTableName,
                columns: ["sharedWishId"]
            )
            for table in ["sharedWish", "sharedWishStep"] {
                for event in ["INSERT", "UPDATE"] {
                    try db.execute(sql: """
                        CREATE TRIGGER \(table)_after_\(event.lowercased())_outbox AFTER \(event) ON \(table)
                        BEGIN
                          INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) VALUES ('\(table)', NEW.id, NEW.updatedAt);
                        END
                        """)
                }
            }
        }

        // GH-223: 둘의 한마디. 새 테이블만 만든다 — 기존 싶·소감·같이 이루기 연결은 그대로다.
        // 받은 글을 채우거나 다시 잠그는 것(`text`만 바꾸기)은 이 기기의 일이라 아웃박스에 쌓지 않는다
        migrator.registerMigration("v25") { db in
            try db.create(table: SharedWishNoteRecord.databaseTableName) { table in
                table.primaryKey("id", .text)
                table.column("sharedWishId", .text).notNull()
                table.column("authorUid", .text).notNull()
                table.column("text", .text)
                table.column("updatedAt", .double).notNull()
                table.column("deletedAt", .double)
            }
            try db.create(
                index: "sharedWishNote_on_sharedWishId",
                on: SharedWishNoteRecord.databaseTableName,
                columns: ["sharedWishId"]
            )
            for event in ["INSERT", "UPDATE OF updatedAt"] {
                try db.execute(sql: """
                    CREATE TRIGGER sharedWishNote_after_\(event == "INSERT" ? "insert" : "update")_outbox AFTER \(event) ON sharedWishNote
                    BEGIN
                      INSERT INTO syncOutbox (tableName, rowId, enqueuedAt) VALUES ('sharedWishNote', NEW.id, NEW.updatedAt);
                    END
                    """)
            }
        }

        return migrator
    }

    /// 서버와 동기화하는 테이블. 부모(`wish`)가 먼저다 (GH-93, 설계 §6.2)
    static let syncedTableNames = [
        WishRecord.databaseTableName,
        WishStepRecord.databaseTableName,
        WishSavingRecord.databaseTableName,
        WishNotificationRecord.databaseTableName,
        WishJournalRecord.databaseTableName,
        WishTagRecord.databaseTableName,
        WishCompanionRecord.databaseTableName,
        WishBudgetItemRecord.databaseTableName,
        SharedWishRecord.databaseTableName,
        SharedWishStepRecord.databaseTableName,
        SharedWishNoteRecord.databaseTableName
    ]

    // MARK: - appMetadata

    static func metadataValue(_ key: String, in db: Database) throws -> String? {
        try String.fetchOne(db, sql: "SELECT value FROM appMetadata WHERE key = ?", arguments: [key])
    }

    static func setMetadata(_ key: String, value: String?, in db: Database) throws {
        if let value {
            try db.execute(sql: "INSERT OR REPLACE INTO appMetadata (key, value) VALUES (?, ?)", arguments: [key, value])
        } else {
            try db.execute(sql: "DELETE FROM appMetadata WHERE key = ?", arguments: [key])
        }
    }

    // MARK: - App Group 공유 DB

    /// 1회 이전을 앱을 다시 켜지 않고 지금 다시 한다 (GH-96 R-10). 성공하면 실패 기록을 지운다.
    /// 다른 프로세스(위젯)가 그사이 끝냈으면 nil 을 돌려준다
    @discardableResult
    static func retrySharedLegacyImport() throws -> LegacyRealmImporter.Report? {
        guard let shared, let databaseURL = sharedDatabaseURL() else {
            throw RepositoryError.noDatabase
        }
        var result: Result<LegacyRealmImporter.Report?, Error> = .success(nil)
        var coordinatorError: NSError?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: databaseURL, options: .forMerging, error: &coordinatorError) { _ in
            result = Result { try LegacyRealmImporter().importIfNeeded(into: shared, markWhenNoRealmFile: true) }
        }
        if let coordinatorError {
            result = .failure(coordinatorError)
        }
        switch result {
        case .success:
            sharedLegacyImportError = nil
        case .failure(let error):
            sharedLegacyImportError = error
            logger.error("Realm 이전 재시도 실패: \(error.localizedDescription, privacy: .public)")
        }
        return try result.get()
    }

    /// App Group 의 DB 파일 위치. 개발 앱·운영 앱이 같은 App Group 을 쓰므로 Realm 이름(dev.realm / default.realm)에서 파일 이름을 딴다
    private static func sharedDatabaseURL() -> URL? {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            return nil
        }
        let fileName = (Bundle.realmName as NSString).deletingPathExtension + ".sqlite"
        return container.appendingPathComponent(fileName)
    }

    private static func openShared() -> AppDatabase? {
        guard let databaseURL = sharedDatabaseURL() else {
            logger.error("App Group 컨테이너를 찾지 못했다")
            return nil
        }
        let isApp = Bundle.main.bundleURL.pathExtension != "appex"

        // 앱·위젯이 동시에 만들거나 마이그레이션하지 않게 파일 코디네이션으로 감싼다 (GRDB "Sharing a Database")
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?
        var database: AppDatabase?
        coordinator.coordinate(writingItemAt: databaseURL, options: .forMerging, error: &coordinatorError) { url in
            do {
                database = try AppDatabase(makeSharedPool(at: url))
            } catch {
                logger.error("DB 를 열지 못했다: \(error.localizedDescription, privacy: .public)")
                return
            }
            guard let database else { return }
            do {
                try LegacyRealmImporter().importIfNeeded(into: database, markWhenNoRealmFile: isApp)
            } catch {
                // 실패하면 아무것도 남기지 않고(트랜잭션) 다음 실행에서 처음부터 다시 한다 (R-19)
                sharedLegacyImportError = error
                logger.error("Realm 이전 실패: \(error.localizedDescription, privacy: .public)")
            }
        }
        if let coordinatorError {
            logger.error("DB 파일 코디네이션 실패: \(coordinatorError.localizedDescription, privacy: .public)")
        }
        return database
    }

    private static func makeSharedPool(at url: URL) throws -> DatabasePool {
        var configuration = Configuration()
        // 다른 프로세스가 쓰는 중이면 바로 실패하지 않고 기다린다
        configuration.busyMode = .timeout(5)
        // 앱이 정지될 때 잠금을 쥔 채로 멈춰 강제 종료(0xdead10cc)되지 않게 한다 (R-11). 알림은 AppDelegate 가 보낸다
        configuration.observesSuspensionNotifications = true
        configuration.prepareDatabase { db in
            // persistent WAL: -shm·-wal 파일을 지우지 않아 다른 프로세스가 언제든 열 수 있다
            if db.configuration.readonly == false {
                var flag: CInt = 1
                let code = withUnsafeMutablePointer(to: &flag) { flagPointer in
                    sqlite3_file_control(db.sqliteConnection, nil, SQLITE_FCNTL_PERSIST_WAL, flagPointer)
                }
                guard code == SQLITE_OK else {
                    throw DatabaseError(resultCode: ResultCode(rawValue: code))
                }
            }
        }
        return try DatabasePool(path: url.path, configuration: configuration)
    }
}

// MARK: - 검사용

extension AppDatabase {
    /// 삭제 표시한 줄까지 테이블 내용을 그대로 읽는다. 1회 이전·삭제 표시를 확인하는 테스트용
    struct Snapshot {
        let wishes: [WishRecord]
        let steps: [WishStepRecord]
        let savings: [WishSavingRecord]
        let notifications: [WishNotificationRecord]
        let journals: [WishJournalRecord]
        let tags: [WishTagRecord]
        let companions: [WishCompanionRecord]
        let budgetItems: [WishBudgetItemRecord]
        let sharedWishes: [SharedWishRecord]
        let sharedSteps: [SharedWishStepRecord]
        let sharedNotes: [SharedWishNoteRecord]
        let metadata: [String: String]
    }

    func snapshot() throws -> Snapshot {
        try writer.read { db in
            Snapshot(
                wishes: try WishRecord.fetchAll(db),
                steps: try WishStepRecord.fetchAll(db),
                savings: try WishSavingRecord.fetchAll(db),
                notifications: try WishNotificationRecord.fetchAll(db),
                journals: try WishJournalRecord.fetchAll(db),
                tags: try WishTagRecord.fetchAll(db),
                companions: try WishCompanionRecord.fetchAll(db),
                budgetItems: try WishBudgetItemRecord.fetchAll(db),
                sharedWishes: try SharedWishRecord.fetchAll(db),
                sharedSteps: try SharedWishStepRecord.fetchAll(db),
                sharedNotes: try SharedWishNoteRecord.fetchAll(db),
                metadata: Dictionary(
                    uniqueKeysWithValues: try Row.fetchAll(db, sql: "SELECT key, value FROM appMetadata")
                        .map { (row: Row) -> (String, String) in (row["key"], row["value"]) }
                )
            )
        }
    }

    /// 예전 스키마(`version`까지 마이그레이션)에 `seedSQL`로 데이터를 넣은 뒤 최신까지 올린 메모리 DB. 마이그레이션 테스트용
    static func makeInMemory(migratedUpTo version: String, seedSQL: [String]) throws -> AppDatabase {
        let queue = try DatabaseQueue()
        try migrator.migrate(queue, upTo: version)
        try queue.write { db in
            for sql in seedSQL {
                try db.execute(sql: sql)
            }
        }
        return try AppDatabase(queue)
    }

    /// 테스트에서 이전 도중 실패를 만들려고 위시 한 줄을 직접 넣는다
    func insertRecord(_ record: WishRecord) throws {
        try writer.write { try record.insert($0) }
    }

    /// 테스트에서 두 기기가 따로 쓴 것처럼 사람 줄을 직접 넣는다 (GH-122)
    func insertRecord(_ record: WishCompanionRecord) throws {
        try writer.write { try record.insert($0) }
    }

    /// 테스트에서 다른 기기가 쓴 것처럼 예산 항목 줄을 직접 넣는다 (GH-181)
    func insertRecord(_ record: WishBudgetItemRecord) throws {
        try writer.write { try record.insert($0) }
    }

    func deleteRecord(_ record: WishRecord) throws {
        _ = try writer.write { try record.delete($0) }
    }
}


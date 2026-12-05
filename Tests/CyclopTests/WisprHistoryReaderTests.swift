import Foundation
import SQLite3
import Testing
@testable import Cyclop

struct WisprHistoryReaderTests {
    private func makeDatabase() throws -> (URL, OpaquePointer) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("wispr-fixture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent("flow.sqlite")
        var database: OpaquePointer?
        guard sqlite3_open(file.path, &database) == SQLITE_OK, let database else {
            throw FixtureError.failed
        }
        try run(database, """
            PRAGMA journal_mode=WAL;
            CREATE TABLE History (
                transcriptEntityId TEXT PRIMARY KEY, pastedText TEXT, formattedText TEXT,
                timestamp TEXT, isArchived INTEGER, status TEXT
            );
            """)
        return (file, database)
    }

    private enum FixtureError: Error { case failed }

    private func run(_ database: OpaquePointer, _ sql: String) throws {
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else { throw FixtureError.failed }
    }

    @Test func readsLatestCommittedRowsWithoutTouchingDatabase() throws {
        let (file, database) = try makeDatabase()
        defer { sqlite3_close(database); try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try run(database, """
            INSERT INTO History VALUES ('old', '', 'older', '2026-01-01', 0, 'formatted');
            INSERT INTO History VALUES ('new', 'pasted', 'formatted', '2026-01-03', 0, 'formatted');
            INSERT INTO History VALUES ('archive', 'hidden', '', '2026-01-04', 1, 'formatted');
            INSERT INTO History VALUES ('empty', '', '', '2026-01-05', 0, 'formatted');
            INSERT INTO History VALUES ('error', 'bad', '', '2026-01-06', 0, 'error');
            """)
        let entries = try WisprHistoryReader.read(from: file)
        #expect(entries.map(\.id) == ["new", "old"])
        #expect(entries.map(\.text) == ["pasted", "older"])
        #expect(try WisprHistoryReader.read(from: file, limit: 1).map(\.id) == ["new"])
    }

    @Test func missingOrIncompatibleDatabaseIsAnError() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        #expect(throws: WisprHistoryReader.ReadError.unavailable) {
            try WisprHistoryReader.read(from: missing)
        }
        let (file, database) = try makeDatabase()
        defer { sqlite3_close(database); try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try run(database, "DROP TABLE History")
        #expect(throws: WisprHistoryReader.ReadError.incompatible) {
            try WisprHistoryReader.read(from: file)
        }
    }
}

import Foundation
import SQLite3

struct WisprDictation: Identifiable, Equatable {
    let id: String
    let text: String
    let timestamp: String
}

/// The Wispr database is an undocumented, read-only integration. Do not copy
/// transcripts to disk, log them, or attempt to change the database.
enum WisprHistoryReader {
    enum ReadError: Error { case unavailable, incompatible, failed }

    static let defaultURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Wispr Flow/flow.sqlite")

    static func read(from url: URL = defaultURL, limit: Int = 30) throws -> [WisprDictation] {
        guard FileManager.default.fileExists(atPath: url.path) else { throw ReadError.unavailable }
        var database: OpaquePointer?
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK,
              let database else {
            if let database { sqlite3_close(database) }
            throw ReadError.unavailable
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 250)

        // Show what was pasted where possible, then fall back to the formatted
        // transcript. Never select audio, screenshots, context, or other data.
        let sql = """
        SELECT transcriptEntityId,
               COALESCE(NULLIF(pastedText, ''), NULLIF(formattedText, '')),
               COALESCE(timestamp, '')
        FROM History
        WHERE COALESCE(isArchived, 0) = 0
          AND (status = 'formatted' OR status = 'raw_transcript' OR status IS NULL)
          AND trim(COALESCE(NULLIF(pastedText, ''), NULLIF(formattedText, ''), '')) <> ''
        ORDER BY timestamp DESC, transcriptEntityId DESC
        LIMIT ?
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else { throw ReadError.incompatible }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(max(0, min(limit, 30))))

        var result: [WisprDictation] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                guard let id = sqlite3_column_text(statement, 0),
                      let text = sqlite3_column_text(statement, 1) else { continue }
                let timestamp = sqlite3_column_text(statement, 2).map { String(cString: $0) } ?? ""
                result.append(WisprDictation(id: String(cString: id), text: String(cString: text), timestamp: timestamp))
            case SQLITE_DONE:
                return result
            default:
                throw ReadError.failed
            }
        }
    }
}

@MainActor
final class WisprDictationStore: ObservableObject {
    @Published private(set) var items: [WisprDictation] = []
    @Published private(set) var unavailable = false

    func reload() {
        do {
            items = try WisprHistoryReader.read()
            unavailable = false
        } catch {
            items = []
            unavailable = true
        }
    }
}

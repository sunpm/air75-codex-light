import Foundation
import SQLite3

final class Sessions {
    private let database: OpaquePointer
    private let query: OpaquePointer
    private var since = Int64(Date().timeIntervalSince1970 * 1000) - 60000
    private var offsets = [String: Int]()
    private var active = [String: Phase]()

    init?() {
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"] ?? NSHomeDirectory() + "/.codex"
        var db: OpaquePointer?
        guard sqlite3_open_v2(home + "/state_5.sqlite", &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            return nil
        }
        let sql = "SELECT rollout_path, updated_at_ms FROM threads WHERE updated_at_ms >= ? AND archived = 0"
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            sqlite3_close(db)
            return nil
        }
        database = db
        query = statement
    }

    deinit {
        sqlite3_finalize(query)
        sqlite3_close(database)
    }

    func poll() -> Phase? {
        var paths = Set(active.keys)
        sqlite3_bind_int64(query, 1, since)
        while sqlite3_step(query) == SQLITE_ROW {
            paths.insert(String(cString: sqlite3_column_text(query, 0)))
            since = max(since, sqlite3_column_int64(query, 1))
        }
        sqlite3_reset(query)

        var ending: Phase?
        for path in paths {
            guard let phase = latestEvent(path) else { continue }
            switch phase {
            case .working, .waiting:
                active[path] = phase
            case .completed, .stopped:
                // Do not replay old completion notices when the app starts.
                if active.removeValue(forKey: path) != nil, ending != .stopped { ending = phase }
            }
        }
        if active.values.contains(.waiting) { return .waiting }
        return active.isEmpty ? ending : .working
    }

    private func latestEvent(_ path: String) -> Phase? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .alwaysMapped) else {
            offsets[path] = nil
            active[path] = nil
            return nil
        }
        let offset = offsets[path] ?? 0
        let start = offset <= data.count ? offset : 0
        // Consume only complete JSONL lines. An in-progress write is read on the next poll.
        guard let end = data[start...].lastIndex(of: 10) else { return nil }
        offsets[path] = end + 1
        var cursor = end
        while cursor > start {
            let previous = data[start..<cursor].lastIndex(of: 10)
            let lineStart = previous.map { $0 + 1 } ?? start
            let line = data[lineStart..<cursor]
            cursor = previous ?? start
            let header = String(decoding: line.prefix(192), as: UTF8.self)
            if header.contains(#""type":"event_msg","payload":{"type":""#) {
                if header.contains(#""type":"task_started""#) { return .working }
                if header.contains(#""type":"task_complete""#) { return .completed }
                if header.contains(#""type":"turn_aborted""#) || header.contains(#""type":"task_failed""#) { return .stopped }
            } else if header.contains(#""type":"response_item","payload":{"type":"function_call""#) {
                if line.range(of: Data(#""name":"request_user_input_async""#.utf8)) != nil ||
                   line.range(of: Data(#""name":"request_user_input""#.utf8)) != nil { return .waiting }
            } else if header.contains(#""type":"response_item","payload":{"type":"message""#),
                      header.contains(#""role":"user""#) {
                return .working
            } else if header.contains(#""type":"response_item","payload":{"type":"function_call_output""#),
                      line.range(of: Data(#"\"answers\":"#.utf8)) != nil {
                return .working
            }
        }
        return nil
    }
}

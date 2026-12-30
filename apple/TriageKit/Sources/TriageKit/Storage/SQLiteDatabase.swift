import Foundation
import SQLite3

/// What went wrong in the storage. It never carries the content of a message.
public enum StorageError: Error, Equatable {
    case sqlite(code: Int32, message: String)
    /// A later version of the app wrote the database.
    case newerSchema(part: String)

    /// Whether the file itself is of no use, unlike a full disk or a file that is in use.
    var needsNewFile: Bool {
        switch self {
        case .newerSchema: true
        case .sqlite(let code, _): [SQLITE_CORRUPT, SQLITE_NOTADB].contains(code & 0xFF)
        }
    }
}

/// A value that SQLite stores.
enum SQLiteValue: Equatable, Sendable {
    case null
    case integer(Int)
    case real(Double)
    case text(String)
    case blob(Data)

    static func flag(_ value: Bool?) -> SQLiteValue { value.map { .integer($0 ? 1 : 0) } ?? .null }
}

/// A thin layer over the system's SQLite library. It is not safe for concurrent use: an actor owns it.
final class SQLiteDatabase {
    private let handle: OpaquePointer

    /// Opens the database file, and creates it when it does not exist.
    init(path: String) throws {
        var handle: OpaquePointer?
        let code = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil)
        guard code == SQLITE_OK, let handle else {
            defer { sqlite3_close_v2(handle) }
            throw StorageError.sqlite(code: code, message: "the database cannot be opened")
        }
        self.handle = handle
        sqlite3_busy_timeout(handle, 5_000)
        try execute("PRAGMA foreign_keys = ON")
        _ = try query("PRAGMA journal_mode = WAL") { _ in }
    }

    deinit { sqlite3_close_v2(handle) }

    /// Runs one statement that returns no rows.
    func execute(_ sql: String, _ values: [SQLiteValue] = []) throws {
        _ = try query(sql, values) { _ in }
    }

    /// Runs every statement of a script.
    func executeScript(_ sql: String) throws {
        let code = sqlite3_exec(handle, sql, nil, nil, nil)
        guard code == SQLITE_OK else { throw failure(code) }
    }

    /// Runs one statement and reads its rows.
    func query<Result>(
        _ sql: String, _ values: [SQLiteValue] = [], read: (Row) throws -> Result
    ) throws -> [Result] {
        var statement: OpaquePointer?
        let code = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard code == SQLITE_OK, let statement else { throw failure(code) }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() { try bind(value, to: statement, at: Int32(index + 1)) }

        var results: [Result] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: results.append(try read(Row(statement: statement)))
            case SQLITE_DONE: return results
            case let code: throw failure(code)
            }
        }
    }

    /// Runs `body` in a transaction. An error takes back everything that it did.
    func transaction<Result>(_ body: () throws -> Result) throws -> Result {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    var lastInsertedID: Int { Int(sqlite3_last_insert_rowid(handle)) }

    private func bind(_ value: SQLiteValue, to statement: OpaquePointer, at index: Int32) throws {
        // Tells SQLite to copy the bytes before the call returns.
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let code =
            switch value {
            case .null: sqlite3_bind_null(statement, index)
            case .integer(let value): sqlite3_bind_int64(statement, index, Int64(value))
            case .real(let value): sqlite3_bind_double(statement, index, value)
            case .text(let value): sqlite3_bind_text(statement, index, value, -1, transient)
            case .blob(let value):
                value.withUnsafeBytes {
                    // A null pointer would store NULL instead of an empty value.
                    $0.isEmpty
                        ? sqlite3_bind_zeroblob(statement, index, 0)
                        : sqlite3_bind_blob64(statement, index, $0.baseAddress, UInt64($0.count), transient)
                }
            }
        guard code == SQLITE_OK else { throw failure(code) }
    }

    private func failure(_ code: Int32) -> StorageError {
        .sqlite(code: code, message: String(cString: sqlite3_errmsg(handle)))
    }

    /// A row of a result. It is valid only while the statement stays on it.
    struct Row {
        fileprivate let statement: OpaquePointer

        func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }
        func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
        func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
        func flag(_ column: Int32) -> Bool? { isNull(column) ? nil : int(column) != 0 }
        func date(_ column: Int32) -> Date? {
            isNull(column) ? nil : Date(timeIntervalSinceReferenceDate: double(column))
        }

        func text(_ column: Int32) -> String {
            sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
        }

        func data(_ column: Int32) -> Data {
            guard let bytes = sqlite3_column_blob(statement, column) else { return Data() }
            return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
        }
    }
}

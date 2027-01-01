import Foundation
#if canImport(CSQLite)
import CSQLite
#else
import SQLite3
#endif

public struct DatabaseError: Error, CustomStringConvertible, Equatable {
    public var code: Int32
    public var message: String
    public var description: String { "Database error \(code): \(message)" }
    /// SQLITE_FULL: the device ran out of space.
    public var isStorageFull: Bool { code & 0xff == 13 }
    /// SQLITE_CORRUPT or SQLITE_NOTADB.
    public var isCorruption: Bool { code & 0xff == 11 || code & 0xff == 26 }
}

public enum Value: Equatable, Sendable {
    case null, int(Int64), real(Double), text(String), blob(Data)
}

protocol Bindable { var bound: Value { get } }
extension Value: Bindable { var bound: Value { self } }
extension Int: Bindable { var bound: Value { .int(Int64(self)) } }
extension Int64: Bindable { var bound: Value { .int(self) } }
extension Double: Bindable { var bound: Value { .real(self) } }
extension Bool: Bindable { var bound: Value { .int(self ? 1 : 0) } }
extension String: Bindable { var bound: Value { .text(self) } }
extension Data: Bindable { var bound: Value { .blob(self) } }
extension Date: Bindable { var bound: Value { .real(timeIntervalSince1970) } }
extension UUID: Bindable { var bound: Value { .text(uuidString) } }
extension Optional: Bindable where Wrapped: Bindable { var bound: Value { self?.bound ?? .null } }

struct Row {
    fileprivate let statement: OpaquePointer

    private func isNull(_ i: Int32) -> Bool { sqlite3_column_type(statement, i) == SQLITE_NULL }
    func int(_ i: Int32) -> Int { Int(sqlite3_column_int64(statement, i)) }
    func double(_ i: Int32) -> Double { sqlite3_column_double(statement, i) }
    func bool(_ i: Int32) -> Bool { int(i) != 0 }
    func string(_ i: Int32) -> String { sqlite3_column_text(statement, i).map { String(cString: $0) } ?? "" }
    func date(_ i: Int32) -> Date { Date(timeIntervalSince1970: double(i)) }
    func data(_ i: Int32) -> Data {
        guard let p = sqlite3_column_blob(statement, i) else { return Data() }
        return Data(bytes: p, count: Int(sqlite3_column_bytes(statement, i)))
    }
    func uuid(_ i: Int32) -> UUID? { UUID(uuidString: string(i)) }
    func intOrNil(_ i: Int32) -> Int? { isNull(i) ? nil : int(i) }
    func doubleOrNil(_ i: Int32) -> Double? { isNull(i) ? nil : double(i) }
    func stringOrNil(_ i: Int32) -> String? { isNull(i) ? nil : string(i) }
    func dateOrNil(_ i: Int32) -> Date? { isNull(i) ? nil : date(i) }
}

/// Small, strict wrapper around SQLite. Statements are cached; every failure throws.
/// Only ever used from inside `LibraryStore`, which serialises access.
final class Database: @unchecked Sendable {
    private var handle: OpaquePointer?
    private var cache: [String: OpaquePointer] = [:]
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK else {
            let e = failure(); sqlite3_close_v2(handle); throw e
        }
        sqlite3_busy_timeout(handle, 3_000)
        try execute("PRAGMA journal_mode = WAL")
        try execute("PRAGMA synchronous = NORMAL")
        try execute("PRAGMA foreign_keys = ON")
    }

    deinit {
        cache.values.forEach { sqlite3_finalize($0) }
        sqlite3_close_v2(handle)
    }

    private func failure() -> DatabaseError {
        DatabaseError(code: sqlite3_extended_errcode(handle), message: String(cString: sqlite3_errmsg(handle)))
    }

    private func statement(_ sql: String) throws -> OpaquePointer {
        if let s = cache[sql] { return s }
        var s: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &s, nil) == SQLITE_OK, let s else { throw failure() }
        cache[sql] = s
        return s
    }

    private func bind(_ args: [Bindable], to s: OpaquePointer) throws {
        for (i, a) in args.enumerated() {
            let n = Int32(i + 1), rc: Int32
            switch a.bound {
            case .null: rc = sqlite3_bind_null(s, n)
            case .int(let v): rc = sqlite3_bind_int64(s, n, v)
            case .real(let v): rc = sqlite3_bind_double(s, n, v)
            case .text(let v): rc = sqlite3_bind_text(s, n, v, -1, Self.transient)
            case .blob(let v): rc = v.withUnsafeBytes { sqlite3_bind_blob(s, n, $0.baseAddress, Int32(v.count), Self.transient) }
            }
            guard rc == SQLITE_OK else { throw failure() }
        }
    }

    @discardableResult
    func query<T>(_ sql: String, _ args: [Bindable] = [], _ map: (Row) throws -> T) throws -> [T] {
        let s = try statement(sql)
        defer { sqlite3_reset(s); sqlite3_clear_bindings(s) }
        try bind(args, to: s)
        var out: [T] = []
        while true {
            switch sqlite3_step(s) {
            case SQLITE_ROW: out.append(try map(Row(statement: s)))
            case SQLITE_DONE: return out
            default: throw failure()
            }
        }
    }

    func run(_ sql: String, _ args: [Bindable] = []) throws { try query(sql, args) { _ in } }

    /// Runs one or more statements without results.
    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw failure() }
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do { let r = try body(); try execute("COMMIT"); return r } catch { try? execute("ROLLBACK"); throw error }
    }

    var version: Int {
        get throws { try query("PRAGMA user_version") { $0.int(0) }.first ?? 0 }
    }

    func isHealthy() -> Bool { (try? query("PRAGMA quick_check(1)") { $0.string(0) }) == ["ok"] }
}

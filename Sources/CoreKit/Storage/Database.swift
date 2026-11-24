import Foundation
import SQLite3

/// A versioned, forward-only schema migration.
public struct Migration: Sendable, Equatable {
    public let version: Int
    public let sql: String

    public init(version: Int, sql: String) {
        self.version = version
        self.sql = sql
    }
}

/// A column as reported by `PRAGMA table_info`.
public struct DatabaseColumn: Sendable, Equatable {
    public let name: String
    public let type: String
    public let isNotNull: Bool
    public let isPrimaryKey: Bool
}

public indirect enum DatabaseError: Error, Equatable, Sendable {
    case openFailed(code: Int32, message: String)
    case closed
    case sqlite(code: Int32, message: String)
    case invalidMigrationPlan(String)
    case migrationFailed(version: Int, underlying: DatabaseError)
    case unknownTable(String)
}

extension DatabaseError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .openFailed(code, message):
            return "Database open failed (SQLite \(code)): \(message)"
        case .closed:
            return "Database is closed"
        case let .sqlite(code, message):
            return "SQLite error \(code): \(message)"
        case let .invalidMigrationPlan(reason):
            return "Invalid migration plan: \(reason)"
        case let .migrationFailed(version, underlying):
            return "Migration \(version) failed: \(underlying.localizedDescription)"
        case let .unknownTable(table):
            return "Unknown table: \(table)"
        }
    }
}

/// A small, serialized SQLite wrapper for P0 infrastructure.
///
/// The database is created only when `Database` is explicitly initialized. The
/// application does not create or migrate a real user database at launch.
public final class Database: @unchecked Sendable {
    public let path: String

    private var handle: OpaquePointer?
    private let lock = NSLock()

    /// P0 creates only the schema needed for history and favorites. Historical
    /// source/result text is never written unless a caller explicitly does so.
    public static let defaultMigrations: [Migration] = [
        Migration(
            version: 1,
            sql: """
            CREATE TABLE IF NOT EXISTS history(
                id TEXT PRIMARY KEY,
                kind TEXT NOT NULL,
                source_text TEXT,
                result_text TEXT,
                source_lang TEXT,
                target_lang TEXT,
                provider_id TEXT,
                created_at REAL NOT NULL,
                meta_json TEXT
            );
            CREATE INDEX IF NOT EXISTS idx_history_created_at ON history(created_at);
            CREATE TABLE IF NOT EXISTS favorites(
                id TEXT PRIMARY KEY,
                history_id TEXT,
                source_text TEXT,
                result_text TEXT,
                created_at REAL NOT NULL,
                FOREIGN KEY(history_id) REFERENCES history(id) ON DELETE SET NULL
            );
            """
        )
    ]

    public init(path: String, migrations: [Migration] = Database.defaultMigrations) throws {
        self.path = path

        let plan = migrations.sorted { $0.version < $1.version }
        var seen = Set<Int>()
        for migration in plan {
            guard migration.version > 0 else {
                throw DatabaseError.invalidMigrationPlan("versions must be positive")
            }
            guard seen.insert(migration.version).inserted else {
                throw DatabaseError.invalidMigrationPlan("duplicate version \(migration.version)")
            }
        }

        var opened: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(path, &opened, flags, nil)
        guard result == SQLITE_OK, let opened else {
            let message = opened.map { String(cString: sqlite3_errmsg($0)) } ?? "unable to open database"
            if let opened {
                sqlite3_close_v2(opened)
            }
            throw DatabaseError.openFailed(code: result, message: message)
        }

        self.handle = opened
        do {
            try configure()
            try bootstrapMigrationsTable()
            try apply(plan)
        } catch {
            sqlite3_close_v2(opened)
            self.handle = nil
            throw error
        }
    }

    deinit {
        close()
    }

    /// Closes the connection. Safe to call more than once.
    public func close() {
        lock.lock()
        defer { lock.unlock() }
        guard let handle else { return }
        sqlite3_close_v2(handle)
        self.handle = nil
    }

    /// Highest applied migration version, or 0 for a fresh database.
    public func schemaVersion() throws -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard handle != nil else { throw DatabaseError.closed }
        return try appliedMigrationVersionsUnlocked().max() ?? 0
    }

    /// Applied versions in ascending order.
    public func appliedMigrationVersions() throws -> [Int] {
        lock.lock()
        defer { lock.unlock() }
        guard handle != nil else { throw DatabaseError.closed }
        return try appliedMigrationVersionsUnlocked()
    }

    /// Read-only schema introspection used by migrations and tests.
    public func tableExists(_ table: String) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard handle != nil else { throw DatabaseError.closed }
        if table.isEmpty { return false }

        let statement = try prepare("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ? LIMIT 1;")
        defer { sqlite3_finalize(statement) }
        try bindText(table, to: statement, index: 1)

        switch sqlite3_step(statement) {
        case SQLITE_ROW:
            return true
        case SQLITE_DONE:
            return false
        case let code:
            throw sqliteError(code: code)
        }
    }

    /// Read-only introspection for a known P0 table.
    public func tableColumns(_ table: String) throws -> [DatabaseColumn] {
        lock.lock()
        defer { lock.unlock() }
        guard handle != nil else { throw DatabaseError.closed }

        let allowed = ["history", "favorites", "schema_migrations"]
        guard allowed.contains(table) else {
            throw DatabaseError.unknownTable(table)
        }

        let statement = try prepare("PRAGMA table_info(\(table));")
        defer { sqlite3_finalize(statement) }

        var columns: [DatabaseColumn] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                let name = sqlite3_column_text(statement, 1).map { String(cString: $0) } ?? ""
                let type = sqlite3_column_text(statement, 2).map { String(cString: $0) } ?? ""
                columns.append(
                    DatabaseColumn(
                        name: name,
                        type: type,
                        isNotNull: sqlite3_column_int(statement, 3) != 0,
                        isPrimaryKey: sqlite3_column_int(statement, 5) != 0
                    )
                )
            case SQLITE_DONE:
                return columns
            case let code:
                throw sqliteError(code: code)
            }
        }
    }

    /// Read-only connection diagnostics.
    public func journalMode() throws -> String {
        lock.lock()
        defer { lock.unlock() }
        guard handle != nil else { throw DatabaseError.closed }

        let statement = try prepare("PRAGMA journal_mode;")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw sqliteError(code: sqlite3_errcode(handle))
        }
        return sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? ""
    }

    /// Read-only connection diagnostics.
    public func foreignKeysEnabled() throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard handle != nil else { throw DatabaseError.closed }

        let statement = try prepare("PRAGMA foreign_keys;")
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw sqliteError(code: sqlite3_errcode(handle))
        }
        return sqlite3_column_int(statement, 0) != 0
    }

    private func configure() throws {
        try exec("PRAGMA journal_mode = WAL;")
        try exec("PRAGMA foreign_keys = ON;")
        try exec("PRAGMA busy_timeout = 5000;")
    }

    private func bootstrapMigrationsTable() throws {
        try exec(
            """
            CREATE TABLE IF NOT EXISTS schema_migrations(
                version INTEGER PRIMARY KEY,
                applied_at REAL NOT NULL
            );
            """
        )
    }

    private func apply(_ plan: [Migration]) throws {
        let applied = Set(try appliedMigrationVersionsUnlocked())
        for migration in plan where !applied.contains(migration.version) {
            try apply(migration)
        }
    }

    private func apply(_ migration: Migration) throws {
        try exec("BEGIN IMMEDIATE;")
        do {
            try exec(migration.sql)
            try recordMigration(version: migration.version)
            try exec("COMMIT;")
        } catch {
            try? exec("ROLLBACK;")
            if let databaseError = error as? DatabaseError {
                throw DatabaseError.migrationFailed(version: migration.version, underlying: databaseError)
            }
            throw DatabaseError.migrationFailed(
                version: migration.version,
                underlying: .sqlite(code: SQLITE_ERROR, message: "unknown migration failure")
            )
        }
    }

    private func recordMigration(version: Int) throws {
        let statement = try prepare("INSERT INTO schema_migrations(version, applied_at) VALUES (?, ?);")
        defer { sqlite3_finalize(statement) }

        guard sqlite3_bind_int(statement, 1, Int32(version)) == SQLITE_OK else {
            throw sqliteError(code: sqlite3_errcode(handle))
        }
        guard sqlite3_bind_double(statement, 2, Date().timeIntervalSince1970) == SQLITE_OK else {
            throw sqliteError(code: sqlite3_errcode(handle))
        }
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw sqliteError(code: sqlite3_errcode(handle))
        }
    }

    private func appliedMigrationVersionsUnlocked() throws -> [Int] {
        let statement = try prepare("SELECT version FROM schema_migrations ORDER BY version ASC;")
        defer { sqlite3_finalize(statement) }

        var versions: [Int] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                versions.append(Int(sqlite3_column_int(statement, 0)))
            case SQLITE_DONE:
                return versions
            case let code:
                throw sqliteError(code: code)
            }
        }
    }

    private func exec(_ sql: String) throws {
        guard let handle else { throw DatabaseError.closed }
        var errorMessage: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(handle, sql, nil, nil, &errorMessage)
        guard result == SQLITE_OK else {
            let message = errorMessage.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(handle))
            if let errorMessage {
                sqlite3_free(errorMessage)
            }
            throw DatabaseError.sqlite(code: result, message: message)
        }
        if let errorMessage {
            sqlite3_free(errorMessage)
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        guard let handle else { throw DatabaseError.closed }
        var statement: OpaquePointer?
        let result = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard result == SQLITE_OK, let statement else {
            throw sqliteError(code: result)
        }
        return statement
    }

    private func bindText(_ value: String, to statement: OpaquePointer, index: Int32) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let result = value.withCString {
            sqlite3_bind_text(statement, index, $0, -1, transient)
        }
        guard result == SQLITE_OK else {
            throw sqliteError(code: result)
        }
    }

    private func sqliteError(code: Int32) -> DatabaseError {
        let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "database is closed"
        return .sqlite(code: code, message: message)
    }
}
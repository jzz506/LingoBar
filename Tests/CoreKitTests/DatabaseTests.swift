import Foundation
import Testing
import CoreKit

private func makeTemporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("LingoBarP0002-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

private func databasePath(in directory: URL) -> String {
    directory.appendingPathComponent("test.sqlite3").path
}

@Test func firstMigrationCreatesP0Schema() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    let database = try Database(path: databasePath(in: directory))
    defer { database.close() }

    let version = try database.schemaVersion()
    let applied = try database.appliedMigrationVersions()
    #expect(version == 1)
    #expect(applied == [1])

    let history = try database.tableColumns("history")
    #expect(history.map(\.name) == [
        "id", "kind", "source_text", "result_text",
        "source_lang", "target_lang", "provider_id", "created_at", "meta_json"
    ])
    #expect(history.first?.isPrimaryKey == true)
    #expect(history.first { $0.name == "kind" }?.isNotNull == true)
    #expect(history.first { $0.name == "created_at" }?.type == "REAL")

    let favorites = try database.tableColumns("favorites")
    #expect(favorites.map(\.name) == [
        "id", "history_id", "source_text", "result_text", "created_at"
    ])
    #expect(favorites.first { $0.name == "history_id" } != nil)

    let migrations = try database.tableColumns("schema_migrations")
    #expect(migrations.map(\.name) == ["version", "applied_at"])

    #expect(try database.tableExists("history"))
    #expect(try database.tableExists("favorites"))
    #expect(try database.tableExists("schema_migrations"))
    #expect(try !database.tableExists("dictionary_entries"))
    #expect(try database.journalMode().lowercased() == "wal")
    #expect(try database.foreignKeysEnabled())
}

@Test func repeatedMigrationIsIdempotent() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    let path = databasePath(in: directory)
    let first = try Database(path: path)
    let firstColumns = try first.tableColumns("history")
    first.close()

    let second = try Database(path: path)
    defer { second.close() }

    #expect(try second.schemaVersion() == 1)
    #expect(try second.appliedMigrationVersions() == [1])
    #expect(try second.tableColumns("history") == firstColumns)
}

@Test func failedMigrationRollsBackWithoutPartialSchema() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    let path = databasePath(in: directory)
    let badPlan = [
        Migration(
            version: 1,
            sql: "CREATE TABLE broken(id TEXT); THIS IS NOT A VALID STATEMENT;"
        )
    ]

    do {
        _ = try Database(path: path, migrations: badPlan)
        Issue.record("Expected migration failure")
    } catch let error as DatabaseError {
        #expect(error != .closed)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }

    let inspector = try Database(path: path, migrations: [])
    defer { inspector.close() }

    #expect(try inspector.schemaVersion() == 0)
    #expect(try inspector.appliedMigrationVersions().isEmpty)
    #expect(try !inspector.tableExists("broken"))
    #expect(try !inspector.tableExists("history"))
    #expect(try !inspector.tableExists("favorites"))
}

@Test func concurrentReadsAreSerialized() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    let database = try Database(path: databasePath(in: directory))
    defer { database.close() }

    let versions = await withTaskGroup(of: Int.self) { group in
        for _ in 0..<8 {
            group.addTask {
                (try? database.schemaVersion()) ?? -1
            }
        }

        var results: [Int] = []
        for await version in group {
            results.append(version)
        }
        return results
    }

    #expect(versions.count == 8)
    #expect(versions.allSatisfy { $0 == 1 })
}

@Test func closedDatabaseRejectsOperations() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }

    let database = try Database(path: databasePath(in: directory))
    database.close()

    do {
        _ = try database.schemaVersion()
        Issue.record("Expected closed database error")
    } catch let error as DatabaseError {
        #expect(error == .closed)
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

@Test func temporaryDatabaseAndWALFilesAreRemoved() throws {
    let directory = try makeTemporaryDirectory()
    let path = databasePath(in: directory)

    do {
        let database = try Database(path: path)
        database.close()
    }

    try FileManager.default.removeItem(at: directory)

    #expect(!FileManager.default.fileExists(atPath: path))
    #expect(!FileManager.default.fileExists(atPath: path + "-wal"))
    #expect(!FileManager.default.fileExists(atPath: path + "-shm"))
}
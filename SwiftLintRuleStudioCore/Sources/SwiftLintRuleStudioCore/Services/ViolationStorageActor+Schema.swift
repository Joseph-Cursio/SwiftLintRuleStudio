import Foundation

extension ViolationStorageActor {
    /// Resolve the database file path, using in-memory or default location as needed
    public static func resolveDatabasePath(databasePath: URL?, useInMemory: Bool) throws -> URL {
        if useInMemory {
            return URL(fileURLWithPath: ":memory:")
        }
        if let customPath = databasePath {
            return customPath
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dbDir = appSupport.appendingPathComponent("SwiftLintRuleStudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: dbDir, withIntermediateDirectories: true)
        return dbDir.appendingPathComponent("violations.db")
    }

    /// Create the database's tables and indexes where they don't already exist. A database from
    /// before `workspace_analyses` gains it here, empty, and one from before `line_fingerprint` that column.
    /// One that lacks an index gains it as well, once it can be written.
    static func createSchema(in database: SQLiteDatabase) throws {
        let createViolationsTable = """
        CREATE TABLE IF NOT EXISTS violations (
            id TEXT PRIMARY KEY,
            workspace_id TEXT NOT NULL,
            rule_id TEXT NOT NULL,
            file_path TEXT NOT NULL,
            line INTEGER NOT NULL,
            column INTEGER,
            severity TEXT NOT NULL,
            message TEXT NOT NULL,
            detected_at REAL NOT NULL,
            resolved_at REAL,
            suppressed INTEGER NOT NULL DEFAULT 0,
            suppression_reason TEXT,
            line_fingerprint TEXT
        );
        """

        // The app looks violations up by id or by workspace, and Rule Detail's count by workspace and rule. No
        // lookup is by rule, file or date alone, so an index on one of those would only slow down storing an analysis.
        let createIndexes = [
            "CREATE INDEX IF NOT EXISTS idx_violations_workspace ON violations(workspace_id);",
            "CREATE INDEX IF NOT EXISTS idx_violations_workspace_rule ON violations(workspace_id, rule_id);",
        ]

        // One row per analyzed workspace: a clean analysis leaves no violations to show it ran.
        let createAnalysesTable = """
        CREATE TABLE IF NOT EXISTS workspace_analyses (
            workspace_id TEXT PRIMARY KEY,
            analyzed_at REAL NOT NULL
        );
        """

        // All or nothing, so that a file the app can't use stays as it was. A database that lacks nothing isn't
        // written to, and opens even while another program has it locked for writing.
        try database.execute("BEGIN;")
        do {
            try database.execute(createViolationsTable)
            if try !hasColumn("line_fingerprint", in: database) {
                try database.execute("ALTER TABLE violations ADD COLUMN line_fingerprint TEXT;")
            }
            try database.execute(createAnalysesTable)
            try database.execute("COMMIT;")
        } catch {
            try? database.execute("ROLLBACK;")
            throw error
        }
        // An index only saves time. Another copy of the app may be using the database, or it may be read-only: the
        // app still opens then, and a later launch adds the index.
        for createIndex in createIndexes {
            try? database.execute(createIndex)
        }
    }

    private static func hasColumn(_ column: String, in database: SQLiteDatabase) throws -> Bool {
        let statement = try database.prepare("SELECT 1 FROM pragma_table_info('violations') WHERE name = ?;")
        statement.bind(column, at: 1)
        switch statement.step() {
        case .row: return true
        case .done: return false
        case .error: throw ViolationStorageError.sqlError(database.lastErrorMessage)
        }
    }
}

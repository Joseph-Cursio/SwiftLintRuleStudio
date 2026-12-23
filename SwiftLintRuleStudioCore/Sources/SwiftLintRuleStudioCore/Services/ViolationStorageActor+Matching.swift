import Foundation

extension ViolationStorageActor {
    /// The violations stored for a workspace, as far as the next analysis needs them.
    func existingStates(for workspaceId: UUID, in database: SQLiteDatabase) throws -> [ViolationMatching.State] {
        let statement = try database.prepare("""
        SELECT rule_id, file_path, line, message, detected_at, resolved_at, suppressed, suppression_reason, column,
            line_fingerprint
        FROM violations WHERE workspace_id = ? ORDER BY rowid;
        """)
        statement.bind(workspaceId.uuidString, at: 1)

        var states: [ViolationMatching.State] = []
        while statement.step() == .row {
            guard let ruleID = statement.columnText(at: 0),
                  let filePath = statement.columnText(at: 1),
                  let message = statement.columnText(at: 3) else {
                continue
            }
            states.append(ViolationMatching.State(
                place: ViolationMatching.Place(
                    ruleID: ruleID,
                    filePath: filePath,
                    line: statement.columnInt(at: 2),
                    column: statement.columnIsNull(at: 8) ? nil : statement.columnInt(at: 8),
                    message: message,
                    lineFingerprint: statement.columnIsNull(at: 9) ? nil : statement.columnText(at: 9)
                ),
                detectedAt: Date(timeIntervalSince1970: statement.columnDouble(at: 4)),
                resolvedAt: statement.columnIsNull(at: 5)
                    ? nil
                    : Date(timeIntervalSince1970: statement.columnDouble(at: 5)),
                suppressed: statement.columnInt(at: 6) != 0,
                suppressionReason: statement.columnIsNull(at: 7) ? nil : statement.columnText(at: 7)
            ))
        }
        return states
    }
}

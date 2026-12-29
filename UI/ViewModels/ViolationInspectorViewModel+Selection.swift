//
//  ViolationInspectorViewModel+Selection.swift
//  SwiftLintRuleStudio
//
//  Created by joe cursio on 12/24/25.
//

import Foundation
import SwiftLintRuleStudioCore

extension ViolationInspectorViewModel {
    /// Whether `selectNextViolation()` would move the selection. With nothing
    /// selected it selects the first violation, so it counts as available.
    var canSelectNextViolation: Bool {
        guard !filteredViolations.isEmpty else { return false }
        guard let currentId = selectedViolationId else { return true }
        guard let currentIndex = filteredViolations.firstIndex(where: { $0.id == currentId }) else { return false }
        return currentIndex < filteredViolations.count - 1
    }

    /// Whether `selectPreviousViolation()` would move the selection. With nothing
    /// selected it selects the last violation, so it counts as available.
    var canSelectPreviousViolation: Bool {
        guard !filteredViolations.isEmpty else { return false }
        guard let currentId = selectedViolationId else { return true }
        guard let currentIndex = filteredViolations.firstIndex(where: { $0.id == currentId }) else { return false }
        return currentIndex > 0
    }

    func selectNextViolation() {
        guard !filteredViolations.isEmpty else { return }
        if let currentId = selectedViolationId,
           let currentIndex = filteredViolations.firstIndex(where: { $0.id == currentId }),
           currentIndex < filteredViolations.count - 1 {
            setPrimarySelection(filteredViolations[currentIndex + 1].id)
        } else if selectedViolationId == nil {
            setPrimarySelection(filteredViolations.first?.id)
        }
    }

    func selectPreviousViolation() {
        guard !filteredViolations.isEmpty else { return }
        if let currentId = selectedViolationId,
           let currentIndex = filteredViolations.firstIndex(where: { $0.id == currentId }),
           currentIndex > 0 {
            setPrimarySelection(filteredViolations[currentIndex - 1].id)
        } else if selectedViolationId == nil {
            setPrimarySelection(filteredViolations.last?.id)
        }
    }

    func selectAll() {
        selectedViolationIds = Set(filteredViolations.map(\.id))
    }

    func deselectAll() {
        selectedViolationIds.removeAll()
    }

    func suppressSelectedViolations(reason: String) async throws {
        try await change(selectedViolationIds) { try await violationStorage.suppressViolations($0, reason: reason) }
    }

    func unsuppressViolations(_ identifiers: Set<UUID>) async throws {
        try await change(identifiers) { try await violationStorage.unsuppressViolations($0) }
    }

    func resolveSelectedViolations() async throws {
        try await change(selectedViolationIds) { try await violationStorage.resolveViolations($0) }
    }

    func reopenViolations(_ identifiers: Set<UUID>) async throws {
        try await change(identifiers) { try await violationStorage.reopenViolations($0) }
    }

    private func change(_ identifiers: Set<UUID>, by update: ([UUID]) async throws -> Void) async throws {
        guard workspaceId != nil else { return }
        do {
            try await update(Array(identifiers))
        } catch {
            markError = error.localizedDescription
            throw error
        }
        // A mark is a DB mutation — repaint from storage rather than re-linting.
        try await reloadViolationsFromStorage()
        // Clear only the ids we processed — a selection the user made while this was
        // in flight must survive.
        selectedViolationIds.subtract(identifiers)
    }
}

extension ViolationInspectorViewModel {
    func syncSelectionFromSet() {
        guard isInitialized, !isUpdatingSelection else { return }
        isUpdatingSelection = true

        if selectedViolationIds.isEmpty {
            selectedViolationId = nil
        } else if let currentId = selectedViolationId, selectedViolationIds.contains(currentId) {
            // Keep current selection
        } else {
            selectedViolationId = filteredViolations.first { selectedViolationIds.contains($0.id) }?.id
        }

        isUpdatingSelection = false
    }

    func syncSelectionFromSingle() {
        guard isInitialized, !isUpdatingSelection else { return }
        isUpdatingSelection = true

        if let selectedViolationId {
            selectedViolationIds = [selectedViolationId]
        } else {
            selectedViolationIds.removeAll()
        }

        isUpdatingSelection = false
    }

    func updateSelectionForFilteredViolations(_ filtered: [Violation]) {
        guard isInitialized, !isUpdatingSelection else { return }
        let filteredIds = Set(filtered.map(\.id))
        let hasInvalidSelection = !selectedViolationIds.isSubset(of: filteredIds)
            || selectedViolationId.map { !filteredIds.contains($0) } ?? false

        guard hasInvalidSelection else { return }

        isUpdatingSelection = true
        selectedViolationIds = selectedViolationIds.intersection(filteredIds)

        if let currentSelectedId = selectedViolationId, !selectedViolationIds.contains(currentSelectedId) {
            selectedViolationId = selectedViolationIds.isEmpty
                ? nil
                : filtered.first { selectedViolationIds.contains($0.id) }?.id
        } else if selectedViolationId == nil {
            selectedViolationId = filtered.first { selectedViolationIds.contains($0.id) }?.id
        }

        isUpdatingSelection = false
    }

    func setPrimarySelection(_ id: UUID?) {
        guard isInitialized else { return }
        isUpdatingSelection = true
        selectedViolationId = id
        selectedViolationIds = id.map { [$0] } ?? []
        isUpdatingSelection = false
    }
}

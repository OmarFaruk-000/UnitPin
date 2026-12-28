//
//  UnitConverterViewModel+History.swift
//  PocketKit
//

import Foundation

enum UnitSaveHistoryOutcome: Equatable, Sendable {
    case saved(ConversionRecord)
    case duplicate
    case invalid
    case failed
}

@MainActor
extension UnitConverterViewModel {
    var filteredHistory: [ConversionRecord] {
        let query = historySearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            return history
        }

        return history.filter { record in
            record.category.localizedCaseInsensitiveContains(query)
                || record.fromValue.localizedCaseInsensitiveContains(query)
                || record.toValue.localizedCaseInsensitiveContains(query)
                || record.fromUnit.localizedCaseInsensitiveContains(query)
                || record.toUnit.localizedCaseInsensitiveContains(query)
                || record.formattedEquation.localizedCaseInsensitiveContains(query)
        }
    }

    /// Captures and prepends the current conversion to `history`, distinguishing between saved, duplicate, invalid, and write-failure states.
    @discardableResult
    func saveCurrentToHistoryOutcome() -> UnitSaveHistoryOutcome {
        guard let record = makeRecord() else {
            return .invalid
        }

        if persistsChanges {
            guard ensureHistoryStoreReadyForWrite() else {
                return .failed
            }
            do {
                let result = try storage.appendHistoryRecordThrowing(record, originID: instanceOriginID)
                history = result.history
                return result.didInsert ? .saved(record) : .duplicate
            } catch {
                return .failed
            }
        }

        if let latest = history.first,
           HistoryStorageService.isConsecutiveDuplicate(record, of: latest) {
            return .duplicate
        }

        history.insert(record, at: 0)
        if history.count > HistoryStorageService.maxHistoryEntries {
            history = Array(history.prefix(HistoryStorageService.maxHistoryEntries))
        }

        return .saved(record)
    }

    /// Captures and prepends the current conversion to `history`, skipping consecutive identical entries.
    /// Returns the newly inserted record, or `nil` if the current conversion is invalid, duplicate, or fails to persist.
    @discardableResult
    func saveCurrentToHistory() -> ConversionRecord? {
        switch saveCurrentToHistoryOutcome() {
        case .saved(let record):
            return record
        case .duplicate, .invalid, .failed:
            return nil
        }
    }

    @discardableResult
    func deleteHistoryItem(_ record: ConversionRecord) -> Bool {
        if persistsChanges {
            guard ensureHistoryStoreReadyForWrite() else {
                return false
            }
            do {
                let hadRecord = history.contains { $0.id == record.id }
                let updated = try storage.removeHistoryRecordsThrowing(
                    ids: [record.id],
                    originID: instanceOriginID
                )
                let didRemove = hadRecord || updated.count < history.count
                history = updated
                selectedHistoryIDs.remove(record.id)
                if history.isEmpty {
                    isEditingHistory = false
                }
                return didRemove
            } catch {
                return false
            }
        }

        let originalCount = history.count
        history.removeAll { $0.id == record.id }
        selectedHistoryIDs.remove(record.id)
        if history.isEmpty {
            isEditingHistory = false
        }
        return history.count != originalCount
    }

    @discardableResult
    func deleteSelectedHistory() -> Bool {
        let idsToRemove = selectedHistoryIDs
        guard !idsToRemove.isEmpty else {
            return false
        }

        if persistsChanges {
            guard ensureHistoryStoreReadyForWrite() else {
                return false
            }
            do {
                let updated = try storage.removeHistoryRecordsThrowing(
                    ids: idsToRemove,
                    originID: instanceOriginID
                )
                history = updated
                selectedHistoryIDs.removeAll()
                if history.isEmpty {
                    isEditingHistory = false
                }
                return true
            } catch {
                return false
            }
        }

        history.removeAll { idsToRemove.contains($0.id) }
        selectedHistoryIDs.removeAll()
        if history.isEmpty {
            isEditingHistory = false
        }
        return true
    }

    @discardableResult
    func clearHistory() -> Bool {
        if persistsChanges {
            guard ensureHistoryStoreReadyForWrite() else {
                return false
            }
            do {
                try storage.saveHistoryThrowing([], originID: instanceOriginID)
            } catch {
                return false
            }
        }

        history.removeAll()
        selectedHistoryIDs.removeAll()
        isEditingHistory = false
        return true
    }

    func copyableValue(for record: ConversionRecord) -> String {
        record.toValue
    }

    func copyableEquation(for record: ConversionRecord) -> String {
        record.formattedEquation
    }
}

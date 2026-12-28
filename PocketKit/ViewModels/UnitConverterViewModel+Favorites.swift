//
//  UnitConverterViewModel+Favorites.swift
//  PocketKit
//

import Foundation

@MainActor
extension UnitConverterViewModel {
    private var effectiveFavoriteStorageModeRawValue: String {
        selectedCategory == .digitalStorage
            ? digitalStorageMode.rawValue
            : DigitalStorageMode.siDecimal.rawValue
    }

    var currentPairSignature: String {
        "\(selectedCategory.rawValue)|\(effectiveFavoriteStorageModeRawValue)|\(fromUnit.id)->\(toUnit.id)"
    }

    var isCurrentPairPinned: Bool {
        let signature = currentPairSignature
        return pinnedPairs.contains { $0.pairSignature == signature }
    }

    @discardableResult
    func pinCurrentPair() -> PinnedConversionPair? {
        if persistsChanges {
            guard ensureFavoritesStoreReadyForWrite() else {
                return nil
            }
        }

        let signature = currentPairSignature
        if let existing = pinnedPairs.first(where: { $0.pairSignature == signature }) {
            return existing
        }

        let pair = PinnedConversionPair(
            categoryRawValue: selectedCategory.rawValue,
            fromUnitID: fromUnit.id,
            toUnitID: toUnit.id,
            fromUnitName: fromUnit.name,
            toUnitName: toUnit.name,
            fromSymbol: fromUnit.symbol,
            toSymbol: toUnit.symbol,
            storageModeRawValue: effectiveFavoriteStorageModeRawValue
        )

        let updated = [pair] + pinnedPairs
        if persistsChanges {
            do {
                try storage.saveFavoritesThrowing(updated, originID: instanceOriginID)
            } catch {
                return nil
            }
        }

        pinnedPairs = updated
        return pair
    }

    @discardableResult
    func unpinPair(id: UUID) -> Bool {
        if persistsChanges {
            guard ensureFavoritesStoreReadyForWrite() else {
                return false
            }
        }

        let updated = pinnedPairs.filter { $0.id != id }
        guard updated.count != pinnedPairs.count else {
            return false
        }

        if persistsChanges {
            do {
                try storage.saveFavoritesThrowing(updated, originID: instanceOriginID)
            } catch {
                return false
            }
        }

        pinnedPairs = updated
        return true
    }

    @discardableResult
    func unpinPair(_ pair: PinnedConversionPair) -> Bool {
        unpinPair(id: pair.id)
    }

    @discardableResult
    func togglePinCurrentPair() -> Bool {
        if persistsChanges {
            guard ensureFavoritesStoreReadyForWrite() else {
                return false
            }
        }

        let signature = currentPairSignature
        if pinnedPairs.contains(where: { $0.pairSignature == signature }) {
            let updated = pinnedPairs.filter { $0.pairSignature != signature }
            if persistsChanges {
                do {
                    try storage.saveFavoritesThrowing(updated, originID: instanceOriginID)
                } catch {
                    return false
                }
            }
            pinnedPairs = updated
            return true
        } else {
            return pinCurrentPair() != nil
        }
    }

    func applyPinnedPair(_ pair: PinnedConversionPair) {
        guard let targetCategory = ConversionCategory(rawValue: pair.categoryRawValue) else {
            return
        }

        let preChangeSnapshot = currentSnapshot()
        let wasLengthFeetSource = (selectedCategory == .length && fromUnit.symbol == "ft")

        performBatchUpdate {
            selectedCategory = targetCategory

            if targetCategory == .digitalStorage,
               let mode = DigitalStorageMode(rawValue: pair.storageModeRawValue) {
                digitalStorageMode = mode
            }

            let units = currentUnits
            if let fromIndex = units.firstIndex(where: { $0.id == pair.fromUnitID })
                ?? targetCategory.unitIndex(
                    matchingStoredName: pair.fromUnitName,
                    mode: digitalStorageMode,
                    includeCrossStandard: true
                ) {
                fromUnitIndex = fromIndex
            } else {
                fromUnitIndex = 0
            }

            if let toIndex = units.firstIndex(where: { $0.id == pair.toUnitID })
                ?? targetCategory.unitIndex(
                    matchingStoredName: pair.toUnitName,
                    mode: digitalStorageMode,
                    includeCrossStandard: true
                ) {
                toUnitIndex = toIndex
            } else {
                toUnitIndex = units.count > 1 ? 1 : 0
            }

            if wasLengthFeetSource,
               let normalized = normalizedValueIfLeavingFeetInches(
                   fromValueString,
                   newCategory: selectedCategory,
                   newFromUnit: fromUnit
               ) {
                fromValueString = normalized
            }

            resetActiveInputSideToSource()
        }

        if currentSnapshot() != preChangeSnapshot {
            recordUndoSnapshot(preChangeSnapshot)
        }

        convertFromSource()
        syncPreferencesFromCurrentState()
    }

    @discardableResult
    func movePinnedPair(from sourceIndex: Int, to destinationIndex: Int) -> Bool {
        if persistsChanges {
            guard ensureFavoritesStoreReadyForWrite() else {
                return false
            }
        }

        guard pinnedPairs.indices.contains(sourceIndex),
              pinnedPairs.indices.contains(destinationIndex),
              sourceIndex != destinationIndex else {
            return false
        }

        var updated = pinnedPairs
        let movedPair = updated.remove(at: sourceIndex)
        updated.insert(movedPair, at: destinationIndex)

        if persistsChanges {
            do {
                try storage.saveFavoritesThrowing(updated, originID: instanceOriginID)
            } catch {
                return false
            }
        }

        pinnedPairs = updated
        return true
    }
}

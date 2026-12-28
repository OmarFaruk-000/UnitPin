//
//  UnitBatch2AuditHardeningTests.swift
//  PocketKitTests
//

import Foundation
import Testing
@testable import PocketKitCore

@Suite("Unit Converter Batch 2 — ViewModel Core, Favorites & History Audit Hardening")
struct UnitBatch2AuditHardeningTests {

    private struct IsolatedUnitStoreEnv: Sendable {
        let store: HistoryStorageService
        let directoryURL: URL
        let suiteName: String

        static func create() -> IsolatedUnitStoreEnv {
            let token = UUID().uuidString
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("PocketKitUnitBatch2Tests-\(token)", isDirectory: true)
            let suiteName = "PocketKitUnitBatch2Tests.\(token)"
            let defaults = UserDefaults(suiteName: suiteName)
            defaults?.removePersistentDomain(forName: suiteName)

            let store = HistoryStorageService(
                baseDirectoryURL: dir,
                legacyDefaults: defaults,
                legacyHistoryKey: "conversion_history_data"
            )
            return IsolatedUnitStoreEnv(
                store: store,
                directoryURL: dir,
                suiteName: suiteName
            )
        }

        func cleanup() {
            let fileManager = FileManager.default
            if fileManager.fileExists(atPath: directoryURL.path) {
                try? fileManager.setAttributes(
                    [.posixPermissions: NSNumber(value: Int16(0o700))],
                    ofItemAtPath: directoryURL.path
                )
                if let enumerator = fileManager.enumerator(at: directoryURL, includingPropertiesForKeys: nil) {
                    for case let itemURL as URL in enumerator {
                        try? fileManager.setAttributes(
                            [.posixPermissions: NSNumber(value: Int16(0o700))],
                            ofItemAtPath: itemURL.path
                        )
                    }
                }
                try? fileManager.removeItem(at: directoryURL)
            }
            if let defaults = UserDefaults(suiteName: suiteName) {
                defaults.removePersistentDomain(forName: suiteName)
            }
        }
    }

    private static func setPermissions(_ mode: Int16, at url: URL) throws {
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: mode)],
            ofItemAtPath: url.path
        )
    }

    private static func makeSampleRecord(
        fromValue: String = "10",
        toValue: String = "1,000",
        category: ConversionCategory = .length,
        fromUnit: String = "Meters (m)",
        toUnit: String = "Centimeters (cm)",
        fromUnitID: String = "length.m",
        toUnitID: String = "length.cm"
    ) -> ConversionRecord {
        ConversionRecord(
            category: category.rawValue,
            fromValue: fromValue,
            fromUnit: fromUnit,
            toValue: toValue,
            toUnit: toUnit,
            timestamp: Date(),
            fromUnitID: fromUnitID,
            toUnitID: toUnitID
        )
    }

    // MARK: - 1. Store Read-Failure Overwrite Protection & Automatic Recovery

    @Test("Unreadable store files set didFailToLoad flags, block overwrites, and recover automatically when readable again")
    @MainActor
    func storeReadFailureProtectsExistingDataAndRecovers() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        // Seed existing data across all 3 stores via a healthy session
        let seedVM = UnitConverterViewModel(storage: env.store, persistsChanges: true)
        seedVM.selectedCategory = .length
        seedVM.fromUnitIndex = 4 // m
        seedVM.toUnitIndex = 5   // km
        seedVM.fromValueString = "2500"
        let seededRecord = try #require(seedVM.saveCurrentToHistory())
        let seededPin = try #require(seedVM.pinCurrentPair())
        seedVM.decimalPrecision = 4
        seedVM.typographyBasePx = 20.0

        // Make all 3 store files unreadable (0o000)
        try Self.setPermissions(0o000, at: env.store.historyFileURL)
        try Self.setPermissions(0o000, at: env.store.favoritesFileURL)
        try Self.setPermissions(0o000, at: env.store.preferencesFileURL)

        let lockedVM = UnitConverterViewModel(storage: env.store, persistsChanges: true)

        #expect(lockedVM.didFailToLoadHistory == true)
        #expect(lockedVM.didFailToLoadFavorites == true)
        #expect(lockedVM.didFailToLoadPreferences == true)
        #expect(lockedVM.history.isEmpty)
        #expect(lockedVM.pinnedPairs.isEmpty)

        // Mutations must refuse to overwrite unreadable store files
        lockedVM.fromValueString = "999"
        #expect(lockedVM.saveCurrentToHistoryOutcome() == .failed)
        #expect(lockedVM.clearHistory() == false)
        #expect(lockedVM.pinCurrentPair() == nil)
        #expect(lockedVM.togglePinCurrentPair() == false)
        lockedVM.decimalPrecision = 6
        lockedVM.typographyBasePx = 24.0

        // Restore readability (0o600) — previously stored data must still be intact!
        try Self.setPermissions(0o600, at: env.store.historyFileURL)
        try Self.setPermissions(0o600, at: env.store.favoritesFileURL)
        try Self.setPermissions(0o600, at: env.store.preferencesFileURL)

        let diskHistoryBeforeRecovery = try env.store.loadHistoryThrowing()
        let diskFavoritesBeforeRecovery = try env.store.loadFavoritesThrowing()
        let diskPrefsBeforeRecovery = try env.store.loadPreferencesThrowing()

        #expect(diskHistoryBeforeRecovery.count == 1)
        #expect(diskHistoryBeforeRecovery.first?.id == seededRecord.id)
        #expect(diskFavoritesBeforeRecovery.count == 1)
        #expect(diskFavoritesBeforeRecovery.first?.id == seededPin.id)
        #expect(diskPrefsBeforeRecovery.decimalPrecision == 4)
        #expect(diskPrefsBeforeRecovery.typographyBasePx == 20.0)

        // Next write on lockedVM automatically recovers and preserves previously stored records
        lockedVM.selectedCategory = .weight
        lockedVM.fromUnitIndex = 3 // kg
        lockedVM.toUnitIndex = 6   // lb
        lockedVM.fromValueString = "50"

        let savedOutcome = lockedVM.saveCurrentToHistoryOutcome()
        guard case .saved(let newRecord) = savedOutcome else {
            Issue.record("Expected .saved after store recovery, got \(savedOutcome)")
            return
        }
        #expect(lockedVM.didFailToLoadHistory == false)
        #expect(lockedVM.history.count == 2)
        #expect(lockedVM.history.first?.id == newRecord.id)
        #expect(lockedVM.history.last?.id == seededRecord.id)

        let newPin = try #require(lockedVM.pinCurrentPair())
        #expect(lockedVM.didFailToLoadFavorites == false)
        #expect(lockedVM.pinnedPairs.count == 2)
        #expect(lockedVM.pinnedPairs.contains { $0.id == seededPin.id })
        #expect(lockedVM.pinnedPairs.contains { $0.id == newPin.id })

        // Preferences recovered and preserved previously stored categoryUnits too
        #expect(lockedVM.didFailToLoadPreferences == false)
        let recoveredPrefs = try env.store.loadPreferencesThrowing()
        #expect(recoveredPrefs.categoryUnits[ConversionCategory.length.rawValue] != nil)
        #expect(recoveredPrefs.categoryUnits[ConversionCategory.weight.rawValue] != nil)
    }

    // MARK: - 2. Transient Reload Failure Preserves In-Memory State

    @Test("reloadHistoryFromStorage, reloadFavoritesFromStorage, and reloadPreferencesFromStorage preserve live state on transient disk read failure")
    @MainActor
    func reloadMethodsPreserveInMemoryStateOnTransientReadError() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let vm = UnitConverterViewModel(storage: env.store, persistsChanges: true)
        vm.selectedCategory = .length
        vm.fromUnitIndex = 4 // m
        vm.toUnitIndex = 5   // km
        vm.fromValueString = "1200"
        let record = try #require(vm.saveCurrentToHistory())
        let pinned = try #require(vm.pinCurrentPair())
        vm.decimalPrecision = 5
        vm.typographyBasePx = 18.0

        try Self.setPermissions(0o000, at: env.store.historyFileURL)
        try Self.setPermissions(0o000, at: env.store.favoritesFileURL)
        try Self.setPermissions(0o000, at: env.store.preferencesFileURL)

        vm.reloadHistoryFromStorage()
        vm.reloadFavoritesFromStorage()
        vm.reloadPreferencesFromStorage()

        #expect(vm.didFailToLoadHistory == true)
        #expect(vm.didFailToLoadFavorites == true)
        #expect(vm.didFailToLoadPreferences == true)
        #expect(vm.history.map(\.id) == [record.id])
        #expect(vm.pinnedPairs.map(\.id) == [pinned.id])
        #expect(vm.decimalPrecision == 5)
        #expect(vm.typographyBasePx == 18.0)

        // Restoring permissions clears failure flags on next reload
        try Self.setPermissions(0o600, at: env.store.historyFileURL)
        try Self.setPermissions(0o600, at: env.store.favoritesFileURL)
        try Self.setPermissions(0o600, at: env.store.preferencesFileURL)

        vm.reloadHistoryFromStorage()
        vm.reloadFavoritesFromStorage()
        vm.reloadPreferencesFromStorage()

        #expect(vm.didFailToLoadHistory == false)
        #expect(vm.didFailToLoadFavorites == false)
        #expect(vm.didFailToLoadPreferences == false)
        #expect(vm.history.map(\.id) == [record.id])
        #expect(vm.pinnedPairs.map(\.id) == [pinned.id])
    }

    // MARK: - 3. Disk-Write-Gated History & Favorites Mutations (Read-Only Directory)

    @Test("Write failures return .failed / false and leave in-memory history and favorites intact")
    @MainActor
    func readOnlyDirectoryPreventsInMemoryDivergence() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let vm = UnitConverterViewModel(storage: env.store, persistsChanges: true)
        vm.selectedCategory = .length
        vm.fromUnitIndex = 4 // m
        vm.toUnitIndex = 5   // km
        vm.fromValueString = "100"
        let record1 = try #require(vm.saveCurrentToHistory())
        let pin1 = try #require(vm.pinCurrentPair())

        vm.fromUnitIndex = 5 // km
        vm.toUnitIndex = 9   // mi
        vm.fromValueString = "50"
        let record2 = try #require(vm.saveCurrentToHistory())
        let pin2 = try #require(vm.pinCurrentPair())

        vm.isEditingHistory = true
        vm.selectedHistoryIDs = [record2.id]

        // Lock store directory to read-only (0o500): reads succeed, temp-file atomic writes fail
        try Self.setPermissions(0o500, at: env.directoryURL)
        defer { try? Self.setPermissions(0o700, at: env.directoryURL) }

        // Saving a brand-new conversion must return .failed, NEVER .duplicate
        vm.fromValueString = "777"
        let saveOutcome = vm.saveCurrentToHistoryOutcome()
        #expect(saveOutcome == .failed)
        #expect(vm.history.count == 2)

        // History deletions & clear must fail cleanly and leave in-memory state intact
        #expect(vm.deleteHistoryItem(record1) == false)
        #expect(vm.history.count == 2)

        #expect(vm.deleteSelectedHistory() == false)
        #expect(vm.history.count == 2)
        #expect(vm.selectedHistoryIDs == [record2.id])
        #expect(vm.isEditingHistory == true)

        #expect(vm.clearHistory() == false)
        #expect(vm.history.count == 2)
        #expect(vm.isEditingHistory == true)

        // Favorites pin / unpin / toggle / reorder must fail cleanly and leave pinnedPairs intact
        vm.fromUnitIndex = 2 // mm
        vm.toUnitIndex = 3   // cm
        #expect(vm.pinCurrentPair() == nil)
        #expect(vm.pinnedPairs.map(\.id) == [pin2.id, pin1.id])

        #expect(vm.unpinPair(pin1) == false)
        #expect(vm.pinnedPairs.map(\.id) == [pin2.id, pin1.id])

        #expect(vm.movePinnedPair(from: 0, to: 1) == false)
        #expect(vm.pinnedPairs.map(\.id) == [pin2.id, pin1.id])

        // Re-select pinned pair and verify togglePinCurrentPair returns false without mutating
        vm.fromUnitIndex = 5 // km
        vm.toUnitIndex = 9   // mi
        #expect(vm.togglePinCurrentPair() == false)
        #expect(vm.pinnedPairs.map(\.id) == [pin2.id, pin1.id])
    }

    // MARK: - 4. Empty Selection Guard in deleteSelectedHistory()

    @Test("deleteSelectedHistory with empty selection returns false and does not rewrite history.json")
    @MainActor
    func deleteSelectedHistoryWithEmptySelectionDoesNotTouchDisk() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let vm = UnitConverterViewModel(storage: env.store, persistsChanges: true)
        vm.fromValueString = "12"
        _ = try #require(vm.saveCurrentToHistory())

        // Lock directory to 0o500 so any write attempt would fail or touch disk,
        // and also verify modification date / return value with writable directory
        let beforeAttrs = try FileManager.default.attributesOfItem(atPath: env.store.historyFileURL.path)
        let beforeModDate = beforeAttrs[.modificationDate] as? Date

        vm.selectedHistoryIDs = []
        let result = vm.deleteSelectedHistory()
        #expect(result == false)
        #expect(vm.history.count == 1)

        let afterAttrs = try FileManager.default.attributesOfItem(atPath: env.store.historyFileURL.path)
        let afterModDate = afterAttrs[.modificationDate] as? Date
        #expect(beforeModDate == afterModDate)
    }

    // MARK: - 5. Self-Echo Storage Notification Filtering & Cross-Instance Sync

    @Test("Self-origin storage notifications are ignored while peer ViewModel instances sync live")
    @MainActor
    func selfEchoFilteredWhilePeerViewModelSyncs() async throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let vmA = UnitConverterViewModel(storage: env.store, persistsChanges: true)
        let vmB = UnitConverterViewModel(storage: env.store, persistsChanges: true)

        // Plant an orphan selection ID in vmA: reloadHistoryFromStorage() prunes unknown IDs,
        // whereas saveCurrentToHistoryOutcome() does not. If vmA echoed its own notification,
        // orphanID would be pruned.
        let orphanSelectionID = UUID()
        vmA.selectedHistoryIDs = [orphanSelectionID]

        vmA.selectedCategory = .length
        vmA.fromUnitIndex = 4 // m
        vmA.toUnitIndex = 5   // km
        vmA.fromValueString = "420"
        let savedRecord = try #require(vmA.saveCurrentToHistory())
        let pinnedPair = try #require(vmA.pinCurrentPair())
        vmA.decimalPrecision = 5

        // Allow main-queue NotificationCenter deliveries to settle
        try await Task.sleep(for: .milliseconds(50))

        // Peer vmB synced all 3 stores via notifications
        #expect(vmB.history.first?.id == savedRecord.id)
        #expect(vmB.pinnedPairs.first?.id == pinnedPair.id)
        #expect(vmB.decimalPrecision == 5)

        // vmA did NOT echo-reload its own history notification
        #expect(vmA.selectedHistoryIDs.contains(orphanSelectionID))

        // Direct verification: posting a notification tagged with vmA's instanceOriginID is ignored by vmA,
        // while posting a notification tagged with a foreign originID triggers reload on vmA.
        let extraRecord = Self.makeSampleRecord(fromValue: "888", toValue: "88,800")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode([extraRecord]).write(to: env.store.historyFileURL, options: .atomic)

        NotificationCenter.default.post(
            name: HistoryStorageService.historyDidChangeNotification,
            object: nil,
            userInfo: [
                HistoryStorageService.storePathUserInfoKey: env.store.baseDirectoryURL.path,
                HistoryStorageService.originIDUserInfoKey: vmA.instanceOriginID
            ]
        )
        try await Task.sleep(for: .milliseconds(40))
        #expect(vmA.history.first?.id == savedRecord.id)

        NotificationCenter.default.post(
            name: HistoryStorageService.historyDidChangeNotification,
            object: nil,
            userInfo: [
                HistoryStorageService.storePathUserInfoKey: env.store.baseDirectoryURL.path,
                HistoryStorageService.originIDUserInfoKey: UUID()
            ]
        )
        try await Task.sleep(for: .milliseconds(40))
        #expect(vmA.history.first?.id == extraRecord.id)
    }

    // MARK: - 6. No-Op Input Binding Writes Preserve Active Side & Expressions

    @Test("Redundant identical writes to fromValueString / toValueString do not flip activeInputSide or clobber math expressions")
    @MainActor
    func redundantInputWritesAreNoOps() {
        let vm = UnitConverterViewModel(persistsChanges: false)
        vm.selectedCategory = .length
        vm.fromUnitIndex = 4 // m
        vm.toUnitIndex = 3   // cm

        // Active source math expression
        vm.fromValueString = "100 + 50"
        #expect(vm.activeInputSide == .source)
        #expect(vm.toValueString == "15,000")

        // Redundant SwiftUI binding write of identical toValueString must NOT flip activeInputSide or clobber "100 + 50"
        let currentTarget = vm.toValueString
        vm.toValueString = currentTarget
        #expect(vm.activeInputSide == .source)
        #expect(vm.fromValueString == "100 + 50")

        // Now switch to active target math expression
        vm.toValueString = "200 + 50"
        #expect(vm.activeInputSide == .target)
        #expect(vm.fromValueString == "2.5")

        // Redundant write of identical fromValueString must NOT flip activeInputSide or clobber "200 + 50"
        let currentSource = vm.fromValueString
        vm.fromValueString = currentSource
        #expect(vm.activeInputSide == .target)
        #expect(vm.toValueString == "200 + 50")
    }

    // MARK: - 7. Unit Index Bounds Clamping, Typography / Precision Upper Bounds & Non-Finite Guards

    @Test("Out-of-bounds unit indices, typographyBasePx, decimalPrecision, and non-finite conversions are safely clamped or guarded")
    @MainActor
    func boundsClampingAndNonFiniteGuards() {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let vm = UnitConverterViewModel(storage: env.store, persistsChanges: true)
        vm.selectedCategory = .temperature // 4 units (0...3)

        vm.fromUnitIndex = 2
        vm.fromUnitIndex = -10
        #expect(vm.fromUnitIndex == 0)
        #expect(vm.fromUnit.id == vm.currentUnits[0].id)

        vm.fromUnitIndex = 999
        #expect(vm.fromUnitIndex == 0)

        vm.toUnitIndex = 3
        vm.toUnitIndex = -5
        #expect(vm.toUnitIndex == 1)
        #expect(vm.toUnit.id == vm.currentUnits[1].id)

        vm.toUnitIndex = 500
        #expect(vm.toUnitIndex == 1)

        // typographyBasePx clamping to 1.0...1000.0 (non-finite -> 16.0)
        vm.typographyBasePx = 0
        #expect(vm.typographyBasePx == 1.0)
        vm.typographyBasePx = -5
        #expect(vm.typographyBasePx == 1.0)
        vm.typographyBasePx = .nan
        #expect(vm.typographyBasePx == 16.0)
        vm.typographyBasePx = .infinity
        #expect(vm.typographyBasePx == 16.0)
        vm.typographyBasePx = 10_000
        #expect(vm.typographyBasePx == 1_000.0)
        #expect(vm.preferences.typographyBasePx == 1_000.0)

        // decimalPrecision clamping: 0...100 in-memory (compat with undo depth test), 0...15 persisted
        vm.decimalPrecision = -3
        #expect(vm.decimalPrecision == 0)
        #expect(vm.preferences.decimalPrecision == 0)

        vm.decimalPrecision = 1_000_000
        #expect(vm.decimalPrecision == UnitConverterViewModel.maxInMemoryDecimalPrecision)
        #expect(vm.preferences.decimalPrecision == UnitConverterPreferences.decimalPrecisionRange.upperBound)

        // Non-finite conversion guard (extreme overflow: 1e308 km -> nm overflows Double)
        vm.selectedCategory = .length
        vm.fromUnitIndex = 5 // km (1e3)
        vm.toUnitIndex = 0   // nm (1e-9)
        vm.fromValueString = "1e308"
        #expect(vm.toValueString == "")
        // Compare Matrix should exclude any overflowed/non-finite rows
        #expect(vm.allConversions.allSatisfy { !$0.value.isEmpty })
        #expect(!vm.allConversions.contains { $0.unitID == "length.nm" })

        // Non-finite reverse conversion guard (convertFromTarget)
        vm.fromUnitIndex = 0 // nm
        vm.toUnitIndex = 5   // km
        vm.toValueString = "1e308"
        #expect(vm.fromValueString == "")
        #expect(vm.allConversions.isEmpty)
    }

    // MARK: - 8. makeRecord() Newline Sanitization & resetUnits() Undo/Persistence

    @Test("makeRecord collapses embedded newlines and resetUnits records undo snapshot and preference")
    @MainActor
    func makeRecordSanitizesNewlinesAndResetUnitsSupportsUndo() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let vm = UnitConverterViewModel(storage: env.store, persistsChanges: true)
        vm.selectedCategory = .length
        vm.fromUnitIndex = 4 // m
        vm.toUnitIndex = 3   // cm

        // Test embedded \n, \r\n, \r, \u{2028}, \u{2029}
        for multilineInput in ["100\n+ 50", "100\r\n+ 50", "100\r+ 50", "100\u{2028}+ 50", "100\u{2029}+ 50"] {
            vm.fromValueString = multilineInput
            let record = try #require(vm.makeRecord())
            #expect(record.fromValue == "100 + 50")
            #expect(!record.fromValue.contains("\n"))
            #expect(!record.fromValue.contains("\r"))
            #expect(!record.fromValue.contains("\u{2028}"))
            #expect(!record.fromValue.contains("\u{2029}"))
            #expect(record.toValue == "15,000")
        }

        // resetUnits() records undo snapshot and updates category unit preference
        vm.fromUnitIndex = 5 // km
        vm.toUnitIndex = 9   // mi
        vm.fromValueString = "42"
        let undoCountBefore = vm.undoStack.count

        vm.resetUnits()

        #expect(vm.fromUnitIndex == 0)
        #expect(vm.toUnitIndex == 1)
        #expect(vm.fromValueString == "1")
        #expect(vm.undoStack.count == undoCountBefore + 1)

        let savedPrefs = try env.store.loadPreferencesThrowing()
        let savedLengthUnits = try #require(savedPrefs.categoryUnits[ConversionCategory.length.rawValue])
        #expect(savedLengthUnits.fromUnitID == vm.currentUnits[0].id)
        #expect(savedLengthUnits.toUnitID == vm.currentUnits[1].id)

        // Undo restores pre-reset state cleanly
        vm.undo()
        #expect(vm.fromUnitIndex == 5)
        #expect(vm.toUnitIndex == 9)
        #expect(vm.fromValueString == "42")
    }

    // MARK: - 9. Smart Query & Search Memoization Invalidation

    @Test("smartQueryMatch and crossCategorySearchResults memoize and invalidate immediately on input changes")
    @MainActor
    func smartQueryAndSearchMemoizationInvalidatesImmediately() throws {
        let vm = UnitConverterViewModel(persistsChanges: false)

        // 1. Query text changes invalidate both caches immediately
        vm.smartQueryText = "10 km to mi"
        let kmMatch1 = try #require(vm.smartQueryMatch)
        let kmMatch2 = try #require(vm.smartQueryMatch)
        #expect(kmMatch1 == kmMatch2)
        #expect(kmMatch1.category == .length)

        vm.smartQueryText = "100 c to f"
        let tempMatch = try #require(vm.smartQueryMatch)
        #expect(tempMatch.category == .temperature)

        // 2. typographyBasePx change invalidates smartQueryMatch immediately
        vm.typographyBasePx = 16.0
        vm.smartQueryText = "2 rem to px"
        let remAt16 = try #require(vm.smartQueryMatch)
        #expect(remAt16.convertedValue == 32.0)

        vm.typographyBasePx = 20.0
        let remAt20 = try #require(vm.smartQueryMatch)
        #expect(remAt20.convertedValue == 40.0)

        // 3. digitalStorageMode change invalidates both smartQueryMatch and crossCategorySearchResults
        vm.digitalStorageMode = .siDecimal
        vm.smartQueryText = "gigabyte"
        let siResults1 = vm.crossCategorySearchResults
        let siResults2 = vm.crossCategorySearchResults
        #expect(siResults1 == siResults2)
        #expect(siResults1.first?.storageMode == .siDecimal)

        vm.digitalStorageMode = .binaryIEC
        vm.smartQueryText = "1024 byte to kib"
        let iecMatch = try #require(vm.smartQueryMatch)
        #expect(iecMatch.storageMode == .binaryIEC)

        vm.smartQueryText = "byte"
        let iecSearch = vm.crossCategorySearchResults
        #expect(iecSearch.contains { $0.storageMode == .binaryIEC })
    }

    // MARK: - 10. ConvertedValue Equatable & Hashable Conformance

    @Test("ConvertedValue conforms to Equatable and Hashable")
    func convertedValueEquatableAndHashable() {
        let a = ConvertedValue(unitID: "length.m", name: "Meters (m)", value: "100")
        let b = ConvertedValue(unitID: "length.m", name: "Meters (m)", value: "100")
        let c = ConvertedValue(unitID: "length.km", name: "Kilometers (km)", value: "0.1")

        #expect(a == b)
        #expect(a != c)
        #expect(a.hashValue == b.hashValue)

        let set: Set<ConvertedValue> = [a, b, c]
        #expect(set.count == 2)
    }
}

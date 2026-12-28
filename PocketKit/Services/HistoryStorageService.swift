//
//  HistoryStorageService.swift
//  PocketKit
//
//  Created by Md. Omar Faruk on 12/9/26.
//

import Foundation

// MARK: - Unit Converter Store I/O Helpers (Self-Contained)

private nonisolated struct UnitFailableDecodable<Element: Decodable & Sendable>: Decodable, Sendable {
    let value: Element?

    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.value = try? container.decode(Element.self)
    }
}

private nonisolated enum UnitStoreIOError: Error, LocalizedError, Sendable {
    case pathIsDirectory(URL)
    case fileTooLarge(URL, byteCount: Int, limit: Int)

    nonisolated var errorDescription: String? {
        switch self {
        case .pathIsDirectory(let url):
            return "Expected a regular file at \(url.path), but found a directory."
        case .fileTooLarge(let url, let byteCount, let limit):
            return "Store file at \(url.path) exceeds the maximum allowed size (\(byteCount) > \(limit) bytes)."
        }
    }
}

private nonisolated enum UnitStoreIOHelper: Sendable {
    nonisolated static let maxStoreFileBytes: Int = 10 * 1024 * 1024

    nonisolated private static let quarantineFormatterLock = NSLock()
    nonisolated private static let quarantineFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()

    nonisolated static func makeISODecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    nonisolated static func ensurePrivateDirectory(at directoryURL: URL) throws {
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: Int16(0o700))]
            )
            try? fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o700))],
                ofItemAtPath: directoryURL.path
            )
        }
    }

    nonisolated static func writePrivateData(_ data: Data, to fileURL: URL) throws {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: fileURL.path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            throw UnitStoreIOError.pathIsDirectory(fileURL)
        }

        let directoryURL = fileURL.deletingLastPathComponent()
        try ensurePrivateDirectory(at: directoryURL)

        let tempURL = directoryURL.appendingPathComponent(
            ".\(fileURL.lastPathComponent).tmp-\(UUID().uuidString)",
            isDirectory: false
        )

        do {
            if !fileManager.createFile(
                atPath: tempURL.path,
                contents: data,
                attributes: [.posixPermissions: NSNumber(value: Int16(0o600))]
            ) {
                try data.write(to: tempURL, options: .withoutOverwriting)
                try? fileManager.setAttributes(
                    [.posixPermissions: NSNumber(value: Int16(0o600))],
                    ofItemAtPath: tempURL.path
                )
            }

            if rename(tempURL.path, fileURL.path) != 0 {
                let errCode = errno
                do {
                    _ = try fileManager.replaceItemAt(fileURL, withItemAt: tempURL)
                } catch {
                    try? fileManager.removeItem(at: tempURL)
                    throw NSError(domain: NSPOSIXErrorDomain, code: Int(errCode))
                }
            }

            try? fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o600))],
                ofItemAtPath: fileURL.path
            )
        } catch {
            try? fileManager.removeItem(at: tempURL)
            throw error
        }
    }

    nonisolated static func readRegularFileData(at fileURL: URL) throws -> Data? {
        let values: URLResourceValues
        do {
            values = try fileURL.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
        } catch let error as NSError where isMissingFileError(error) {
            return nil
        }

        if values.isDirectory == true {
            throw UnitStoreIOError.pathIsDirectory(fileURL)
        }

        if let fileSize = values.fileSize, fileSize > maxStoreFileBytes {
            throw UnitStoreIOError.fileTooLarge(fileURL, byteCount: fileSize, limit: maxStoreFileBytes)
        }

        return try Data(contentsOf: fileURL)
    }

    nonisolated static func decodeJSON<T: Decodable & Sendable>(_ type: T.Type, from data: Data) -> T? {
        guard !data.isEmpty else { return nil }

        let isoDecoder = makeISODecoder()
        if let decoded = try? isoDecoder.decode(type, from: data) {
            return decoded
        }

        let fallbackDecoder = JSONDecoder()
        return try? fallbackDecoder.decode(type, from: data)
    }

    nonisolated static func decodeLossyArray<T: Decodable & Sendable>(
        _ type: T.Type,
        from data: Data,
        fileURL: URL,
        decoder: JSONDecoder = UnitStoreIOHelper.makeISODecoder()
    ) -> (items: [T], hadCorruptElements: Bool) {
        guard !data.isEmpty else {
            return ([], false)
        }

        let primaryResult = try? decoder.decode([UnitFailableDecodable<T>].self, from: data)
        let primaryItems = primaryResult?.compactMap(\.value)

        let chosenResult: [UnitFailableDecodable<T>]?
        let chosenItems: [T]

        if let primaryResult, let primaryItems, primaryItems.count == primaryResult.count {
            chosenResult = primaryResult
            chosenItems = primaryItems
        } else {
            let fallbackDecoder = JSONDecoder()
            let fallbackResult = try? fallbackDecoder.decode([UnitFailableDecodable<T>].self, from: data)
            let fallbackItems = fallbackResult?.compactMap(\.value) ?? []

            if let primaryResult, let primaryItems {
                if fallbackResult != nil, fallbackItems.count > primaryItems.count {
                    chosenResult = fallbackResult
                    chosenItems = fallbackItems
                } else {
                    chosenResult = primaryResult
                    chosenItems = primaryItems
                }
            } else if let fallbackResult {
                chosenResult = fallbackResult
                chosenItems = fallbackItems
            } else {
                chosenResult = nil
                chosenItems = []
            }
        }

        guard let decodedArray = chosenResult else {
            quarantineCorruptFileIfNeeded(at: fileURL, copyOnly: false)
            return ([], true)
        }

        if decodedArray.isEmpty {
            return ([], false)
        }

        if chosenItems.isEmpty {
            quarantineCorruptFileIfNeeded(at: fileURL, copyOnly: false)
            return ([], true)
        }

        if chosenItems.count < decodedArray.count {
            quarantineCorruptFileIfNeeded(at: fileURL, copyOnly: true)
            return (chosenItems, true)
        }

        return (chosenItems, false)
    }

    nonisolated static func quarantineCorruptFileIfNeeded(at fileURL: URL, copyOnly: Bool) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path) else { return }

        let stem = fileURL.deletingPathExtension().lastPathComponent
        let ext = fileURL.pathExtension.isEmpty ? "json" : fileURL.pathExtension
        let timestamp = currentQuarantineTimestamp()
        let shortUUID = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)).lowercased()
        let backupName = "\(stem).corrupt-\(timestamp)-\(shortUUID).\(ext)"
        let backupURL = fileURL.deletingLastPathComponent().appendingPathComponent(backupName, isDirectory: false)

        do {
            if copyOnly {
                try fileManager.copyItem(at: fileURL, to: backupURL)
            } else {
                try fileManager.moveItem(at: fileURL, to: backupURL)
            }
            try? fileManager.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o600))],
                ofItemAtPath: backupURL.path
            )
        } catch {
            // Quarantine is best-effort.
        }
    }

    nonisolated private static func currentQuarantineTimestamp() -> String {
        quarantineFormatterLock.withLock {
            quarantineFormatter.string(from: Date())
        }
    }

    nonisolated private static func isMissingFileError(_ error: NSError) -> Bool {
        if error.domain == NSCocoaErrorDomain,
           error.code == NSFileReadNoSuchFileError || error.code == NSFileNoSuchFileError {
            return true
        }
        if error.domain == NSPOSIXErrorDomain,
           error.code == Int(ENOENT) {
            return true
        }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return isMissingFileError(underlying)
        }
        return false
    }
}

// MARK: - HistoryStorageService

final class HistoryStorageService: Sendable {
    nonisolated static let maxHistoryEntries: Int = 200
    nonisolated static let shared = HistoryStorageService()
    nonisolated static let historyDidChangeNotification = Notification.Name("PocketKit.UnitConverter.HistoryDidChange")
    nonisolated static let favoritesDidChangeNotification = Notification.Name("PocketKit.UnitConverter.FavoritesDidChange")
    nonisolated static let preferencesDidChangeNotification = Notification.Name("PocketKit.UnitConverter.PreferencesDidChange")
    nonisolated static let storePathUserInfoKey = "storePath"
    nonisolated static let originIDUserInfoKey = "originID"

    nonisolated static var defaultBaseDirectoryURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PocketKit", isDirectory: true)
            .appendingPathComponent("UnitConverter", isDirectory: true)
    }

    nonisolated let baseDirectoryURL: URL
    nonisolated(unsafe) private let legacyDefaults: UserDefaults?
    nonisolated private let legacyHistoryKey: String
    nonisolated private let ioLock = NSLock()

    nonisolated var historyFileURL: URL {
        baseDirectoryURL.appendingPathComponent("history.json", isDirectory: false)
    }

    nonisolated var favoritesFileURL: URL {
        baseDirectoryURL.appendingPathComponent("favorites.json", isDirectory: false)
    }

    nonisolated var preferencesFileURL: URL {
        baseDirectoryURL.appendingPathComponent("preferences.json", isDirectory: false)
    }

    nonisolated init(
        baseDirectoryURL: URL = HistoryStorageService.defaultBaseDirectoryURL,
        legacyDefaults: UserDefaults? = .standard,
        legacyHistoryKey: String = "conversion_history_data"
    ) {
        self.baseDirectoryURL = baseDirectoryURL
        self.legacyDefaults = legacyDefaults
        self.legacyHistoryKey = legacyHistoryKey
    }

    // MARK: - Duplicate Comparison Helper

    nonisolated static func isConsecutiveDuplicate(
        _ record: ConversionRecord,
        of latest: ConversionRecord
    ) -> Bool {
        guard latest.category == record.category,
              latest.fromValue == record.fromValue,
              latest.toValue == record.toValue,
              latest.storageModeRawValue == record.storageModeRawValue else {
            return false
        }

        let fromMatches: Bool
        if let recordFromID = record.fromUnitID, let latestFromID = latest.fromUnitID {
            fromMatches = (recordFromID == latestFromID)
        } else {
            fromMatches = (latest.fromUnit == record.fromUnit)
        }

        let toMatches: Bool
        if let recordToID = record.toUnitID, let latestToID = latest.toUnitID {
            toMatches = (recordToID == latestToID)
        } else {
            toMatches = (latest.toUnit == record.toUnit)
        }

        return fromMatches && toMatches
    }

    // MARK: - History

    nonisolated func saveHistory(_ history: [ConversionRecord]) {
        try? saveHistoryThrowing(history)
    }

    nonisolated func saveHistoryThrowing(_ history: [ConversionRecord], originID: UUID? = nil) throws {
        try ioLock.withLock {
            let cappedHistory = Array(history.prefix(Self.maxHistoryEntries))
            try writeAtomically(cappedHistory, to: historyFileURL)
        }

        postHistoryDidChange(originID: originID)
    }

    nonisolated func appendHistoryRecordThrowing(
        _ record: ConversionRecord,
        originID: UUID? = nil
    ) throws -> (history: [ConversionRecord], didInsert: Bool) {
        let result: (history: [ConversionRecord], didInsert: Bool) = try ioLock.withLock {
            let current = try loadHistoryLockedThrowing()

            if let latest = current.first,
               Self.isConsecutiveDuplicate(record, of: latest) {
                return (current, false)
            }

            let updated = Array(([record] + current).prefix(Self.maxHistoryEntries))
            try writeAtomically(updated, to: historyFileURL)
            return (updated, true)
        }

        if result.didInsert {
            postHistoryDidChange(originID: originID)
        }
        return result
    }

    nonisolated func appendHistoryRecord(_ record: ConversionRecord) -> (history: [ConversionRecord], didInsert: Bool) {
        do {
            return try appendHistoryRecordThrowing(record)
        } catch {
            let current = (try? loadHistoryThrowing()) ?? []
            return (current, false)
        }
    }

    nonisolated func removeHistoryRecordsThrowing(
        ids: Set<UUID>,
        originID: UUID? = nil
    ) throws -> [ConversionRecord] {
        let result: (history: [ConversionRecord], didChange: Bool) = try ioLock.withLock {
            let current = try loadHistoryLockedThrowing()
            guard !ids.isEmpty else {
                return (current, false)
            }
            let updated = current.filter { !ids.contains($0.id) }
            guard updated.count != current.count else {
                return (current, false)
            }
            try writeAtomically(updated, to: historyFileURL)
            return (updated, true)
        }

        if result.didChange {
            postHistoryDidChange(originID: originID)
        }
        return result.history
    }

    nonisolated func removeHistoryRecords(ids: Set<UUID>) -> [ConversionRecord] {
        do {
            return try removeHistoryRecordsThrowing(ids: ids)
        } catch {
            return (try? loadHistoryThrowing()) ?? []
        }
    }

    nonisolated func loadHistoryThrowing() throws -> [ConversionRecord] {
        try ioLock.withLock {
            try loadHistoryLockedThrowing()
        }
    }

    nonisolated func loadHistory() -> [ConversionRecord] {
        (try? loadHistoryThrowing()) ?? []
    }

    nonisolated private func loadHistoryLockedThrowing() throws -> [ConversionRecord] {
        if let data = try UnitStoreIOHelper.readRegularFileData(at: historyFileURL) {
            guard !data.isEmpty else {
                return []
            }
            let decoded = UnitStoreIOHelper.decodeLossyArray(
                ConversionRecord.self,
                from: data,
                fileURL: historyFileURL
            )
            return Array(decoded.items.prefix(Self.maxHistoryEntries))
        }

        // One-time migration from legacy UserDefaults storage when history.json does not exist yet
        guard let legacyDefaults,
              let legacyData = legacyDefaults.data(forKey: legacyHistoryKey),
              !legacyData.isEmpty,
              let decodedLegacy = UnitStoreIOHelper.decodeJSON([ConversionRecord].self, from: legacyData) else {
            return []
        }

        let migrated = Array(decodedLegacy.prefix(Self.maxHistoryEntries))
        if (try? writeAtomically(migrated, to: historyFileURL)) != nil {
            legacyDefaults.removeObject(forKey: legacyHistoryKey)
        }
        return migrated
    }

    // MARK: - Pinned Favorites

    nonisolated func loadFavoritesThrowing() throws -> [PinnedConversionPair] {
        try ioLock.withLock {
            guard let data = try UnitStoreIOHelper.readRegularFileData(at: favoritesFileURL) else {
                return []
            }
            guard !data.isEmpty else {
                return []
            }
            let decoded = UnitStoreIOHelper.decodeLossyArray(
                PinnedConversionPair.self,
                from: data,
                fileURL: favoritesFileURL
            )
            return decoded.items
        }
    }

    nonisolated func loadFavorites() -> [PinnedConversionPair] {
        (try? loadFavoritesThrowing()) ?? []
    }

    nonisolated func saveFavoritesThrowing(
        _ favorites: [PinnedConversionPair],
        originID: UUID? = nil
    ) throws {
        try ioLock.withLock {
            try writeAtomically(favorites, to: favoritesFileURL)
        }

        postFavoritesDidChange(originID: originID)
    }

    nonisolated func saveFavorites(_ favorites: [PinnedConversionPair]) {
        try? saveFavoritesThrowing(favorites)
    }

    // MARK: - Preferences

    nonisolated func loadPreferencesThrowing() throws -> UnitConverterPreferences {
        try ioLock.withLock {
            guard let data = try UnitStoreIOHelper.readRegularFileData(at: preferencesFileURL) else {
                return .default
            }
            guard !data.isEmpty else {
                return .default
            }
            if let preferences = UnitStoreIOHelper.decodeJSON(UnitConverterPreferences.self, from: data) {
                return preferences
            }
            UnitStoreIOHelper.quarantineCorruptFileIfNeeded(at: preferencesFileURL, copyOnly: false)
            return .default
        }
    }

    nonisolated func loadPreferences() -> UnitConverterPreferences {
        (try? loadPreferencesThrowing()) ?? .default
    }

    nonisolated func savePreferencesThrowing(
        _ preferences: UnitConverterPreferences,
        originID: UUID? = nil
    ) throws {
        try ioLock.withLock {
            try writeAtomically(preferences, to: preferencesFileURL)
        }

        postPreferencesDidChange(originID: originID)
    }

    nonisolated func savePreferences(_ preferences: UnitConverterPreferences) {
        try? savePreferencesThrowing(preferences)
    }

    // MARK: - Maintenance

    nonisolated func clearAllData() {
        ioLock.withLock {
            let fileManager = FileManager.default
            for url in [historyFileURL, favoritesFileURL, preferencesFileURL] {
                if fileManager.fileExists(atPath: url.path) {
                    try? fileManager.removeItem(at: url)
                }
            }
            legacyDefaults?.removeObject(forKey: legacyHistoryKey)
        }

        postHistoryDidChange()
        postFavoritesDidChange()
        postPreferencesDidChange()
    }

    // MARK: - Notifications

    nonisolated private func postHistoryDidChange(originID: UUID? = nil) {
        postStoreNotification(name: Self.historyDidChangeNotification, originID: originID)
    }

    nonisolated private func postFavoritesDidChange(originID: UUID? = nil) {
        postStoreNotification(name: Self.favoritesDidChangeNotification, originID: originID)
    }

    nonisolated private func postPreferencesDidChange(originID: UUID? = nil) {
        postStoreNotification(name: Self.preferencesDidChangeNotification, originID: originID)
    }

    nonisolated private func postStoreNotification(name: Notification.Name, originID: UUID? = nil) {
        var userInfo: [AnyHashable: Any] = [Self.storePathUserInfoKey: baseDirectoryURL.path]
        if let originID {
            userInfo[Self.originIDUserInfoKey] = originID
        }
        NotificationCenter.default.post(
            name: name,
            object: nil,
            userInfo: userInfo
        )
    }

    // MARK: - Atomic JSON Helpers

    nonisolated private func writeAtomically<T: Encodable>(_ value: T, to fileURL: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        let data = try encoder.encode(value)
        try UnitStoreIOHelper.writePrivateData(data, to: fileURL)
    }
}

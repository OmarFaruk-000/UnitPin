//
//  UnitBatch1AAuditHardeningTests.swift
//  PocketKitTests
//

import Foundation
import Testing
@testable import PocketKitCore

@Suite("Unit Converter Batch 1A — Models & Offline Storage Audit Hardening")
struct UnitBatch1AAuditHardeningTests {

    private struct IsolatedUnitStoreEnv: Sendable {
        let store: HistoryStorageService
        let directoryURL: URL
        let suiteName: String
        let legacyHistoryKey: String

        static func create(legacyHistoryKey: String = "conversion_history_data") -> IsolatedUnitStoreEnv {
            let token = UUID().uuidString
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("PocketKitUnitBatch1ATests-\(token)", isDirectory: true)
            let suiteName = "PocketKitUnitBatch1ATests.\(token)"
            let defaults = UserDefaults(suiteName: suiteName)
            defaults?.removePersistentDomain(forName: suiteName)

            let store = HistoryStorageService(
                baseDirectoryURL: dir,
                legacyDefaults: defaults,
                legacyHistoryKey: legacyHistoryKey
            )
            return IsolatedUnitStoreEnv(
                store: store,
                directoryURL: dir,
                suiteName: suiteName,
                legacyHistoryKey: legacyHistoryKey
            )
        }

        func makeLegacyDefaults() -> UserDefaults? {
            UserDefaults(suiteName: suiteName)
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

        func quarantineBackups(withPrefix prefix: String) throws -> [URL] {
            let contents = try FileManager.default.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: nil
            )
            return contents.filter { url in
                let name = url.lastPathComponent
                return name.hasPrefix(prefix) && name.hasSuffix(".json")
            }
        }
    }

    private static func posixPermissions(at url: URL) throws -> Int {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let raw = try #require(attributes[.posixPermissions] as? NSNumber)
        return raw.intValue & 0o777
    }

    private static func makeSampleRecord(
        id: UUID = UUID(),
        category: String = ConversionCategory.length.rawValue,
        fromValue: String = "10",
        fromUnit: String = "Meters (m)",
        toValue: String = "1,000",
        toUnit: String = "Centimeters (cm)",
        timestamp: Date = Date(timeIntervalSince1970: 1_735_000_000),
        fromUnitID: String? = "length.m",
        toUnitID: String? = "length.cm",
        storageModeRawValue: String? = nil
    ) -> ConversionRecord {
        ConversionRecord(
            id: id,
            category: category,
            fromValue: fromValue,
            fromUnit: fromUnit,
            toValue: toValue,
            toUnit: toUnit,
            timestamp: timestamp,
            fromUnitID: fromUnitID,
            toUnitID: toUnitID,
            storageModeRawValue: storageModeRawValue
        )
    }

    private static func makeSampleFavorite(
        id: UUID = UUID(),
        categoryRawValue: String = ConversionCategory.length.rawValue,
        fromUnitID: String = "length.m",
        toUnitID: String = "length.ft",
        fromUnitName: String = "Meters (m)",
        toUnitName: String = "Feet (ft)",
        fromSymbol: String = "m",
        toSymbol: String = "ft",
        storageModeRawValue: String = DigitalStorageMode.siDecimal.rawValue,
        createdAt: Date = Date(timeIntervalSince1970: 1_735_000_000)
    ) -> PinnedConversionPair {
        PinnedConversionPair(
            id: id,
            categoryRawValue: categoryRawValue,
            fromUnitID: fromUnitID,
            toUnitID: toUnitID,
            fromUnitName: fromUnitName,
            toUnitName: toUnitName,
            fromSymbol: fromSymbol,
            toSymbol: toSymbol,
            storageModeRawValue: storageModeRawValue,
            createdAt: createdAt
        )
    }

    // MARK: - 1. Cached Unit Catalogs & Greek Mu / Temperature / British Aliases

    @Test("Cached unit catalogs stay consistent and include Greek mu, degree symbols, and British -re aliases")
    func cachedUnitCatalogsAndAliases() async throws {
        // Verify nonisolated accessibility from a detached background task
        await Task.detached {
            for category in ConversionCategory.allCases {
                let firstCall = category.units(mode: .siDecimal)
                let secondCall = category.units(mode: .siDecimal)
                #expect(firstCall == secondCall)
                #expect(!firstCall.isEmpty)
                #expect(!category.id.isEmpty)
                #expect(!category.icon.isEmpty)
                #expect(!category.group.id.isEmpty)
            }

            let siCross1 = ConversionCategory.digitalStorage.crossStandardUnits(primaryMode: .siDecimal)
            let siCross2 = ConversionCategory.digitalStorage.crossStandardUnits(primaryMode: .siDecimal)
            #expect(siCross1 == siCross2)
            #expect(siCross1.count == 12)
            #expect(siCross1.first(where: { $0.id == "storage.gb_si" }) != nil)
            #expect(siCross1.first(where: { $0.id == "storage.gib_iec" }) != nil)

            let iecCross1 = ConversionCategory.digitalStorage.crossStandardUnits(primaryMode: .binaryIEC)
            let iecCross2 = ConversionCategory.digitalStorage.crossStandardUnits(primaryMode: .binaryIEC)
            #expect(iecCross1 == iecCross2)
            #expect(iecCross1.count == 12)
            #expect(iecCross1[2].id == "storage.kib_iec")
            #expect(iecCross1[7].id == "storage.kb_si")
        }.value

        // Greek small letter mu (U+03BC) alongside micro sign (U+00B5)
        let um = try #require(ConversionCategory.length.units().first(where: { $0.id == "length.um" }))
        #expect(um.aliases.contains("\u{00B5}m"))
        #expect(um.aliases.contains("\u{03BC}m"))

        let ug = try #require(ConversionCategory.weight.units().first(where: { $0.id == "weight.ug" }))
        #expect(ug.aliases.contains("\u{00B5}g"))
        #expect(ug.aliases.contains("\u{03BC}g"))

        let us = try #require(ConversionCategory.time.units().first(where: { $0.id == "time.us" }))
        #expect(us.aliases.contains("\u{00B5}s"))
        #expect(us.aliases.contains("\u{03BC}s"))

        // Precomposed temperature symbols
        let celsius = ConversionCategory.temperature.units().first(where: { $0.id == "temp.c" })
        #expect(celsius?.aliases.contains("℃") == true)
        let fahrenheit = ConversionCategory.temperature.units().first(where: { $0.id == "temp.f" })
        #expect(fahrenheit?.aliases.contains("℉") == true)

        // British -re spellings across Area, Volume, and Typography
        let areaUnits = ConversionCategory.area.units()
        #expect(areaUnits.first(where: { $0.id == "area.mm2" })?.aliases.contains("square millimetre") == true)
        #expect(areaUnits.first(where: { $0.id == "area.mm2" })?.aliases.contains("square millimetres") == true)
        #expect(areaUnits.first(where: { $0.id == "area.cm2" })?.aliases.contains("square centimetre") == true)
        #expect(areaUnits.first(where: { $0.id == "area.cm2" })?.aliases.contains("square centimetres") == true)
        #expect(areaUnits.first(where: { $0.id == "area.m2" })?.aliases.contains("square metre") == true)
        #expect(areaUnits.first(where: { $0.id == "area.m2" })?.aliases.contains("square metres") == true)
        #expect(areaUnits.first(where: { $0.id == "area.km2" })?.aliases.contains("square kilometre") == true)
        #expect(areaUnits.first(where: { $0.id == "area.km2" })?.aliases.contains("square kilometres") == true)

        let volumeM3 = ConversionCategory.volume.units().first(where: { $0.id == "volume.m3" })
        #expect(volumeM3?.aliases.contains("cubic metre") == true)
        #expect(volumeM3?.aliases.contains("cubic metres") == true)

        let typoUnits = ConversionCategory.typography.units()
        #expect(typoUnits.first(where: { $0.id == "typo.mm" })?.aliases.contains("millimetre") == true)
        #expect(typoUnits.first(where: { $0.id == "typo.mm" })?.aliases.contains("millimetres") == true)
        #expect(typoUnits.first(where: { $0.id == "typo.cm" })?.aliases.contains("centimetre") == true)
        #expect(typoUnits.first(where: { $0.id == "typo.cm" })?.aliases.contains("centimetres") == true)
    }

    // MARK: - 2. NamedDimension Convenience Init & Equality Safety

    @Test("NamedDimension convenience init recognizes centigrade/℃/℉ and guards invalid linear baseValue")
    func namedDimensionConvenienceInitAndEquality() {
        let centigrade = NamedDimension(name: "Centigrade", symbol: "C", baseValue: 0, isTemperature: true)
        #expect(centigrade.id == "temp.c")
        #expect(centigrade.scale == .temperature(.celsius))
        #expect(centigrade.isTemperature)

        let unicodeCelsius = NamedDimension(name: "Temp", symbol: "℃", baseValue: 0, isTemperature: true)
        #expect(unicodeCelsius.id == "temp.c")
        #expect(unicodeCelsius.scale == .temperature(.celsius))

        let unicodeFahrenheit = NamedDimension(name: "Temp", symbol: "℉", baseValue: 0, isTemperature: true)
        #expect(unicodeFahrenheit.id == "temp.f")
        #expect(unicodeFahrenheit.scale == .temperature(.fahrenheit))

        // Invalid linear base values sanitize to 1.0
        for invalid in [0.0, -3.5, Double.nan, Double.infinity, -Double.infinity] {
            let dim = NamedDimension(name: "Custom", symbol: "cu", baseValue: invalid, isTemperature: false)
            #expect(dim.baseValue == 1.0)
            #expect(!dim.isTemperature)
        }

        // Valid linear base value is preserved
        let validLinear = NamedDimension(name: "Furlong", symbol: "fur", baseValue: 201.168)
        #expect(validLinear.baseValue == 201.168)

        // Equality considers id, name, symbol, and scale (not id alone)
        let dimA = NamedDimension(id: "custom.x", name: "Unit A", symbol: "a", scale: .linear(1.0))
        let dimB = NamedDimension(id: "custom.x", name: "Unit A", symbol: "a", scale: .linear(2.0))
        let dimC = NamedDimension(id: "custom.x", name: "Unit A", symbol: "b", scale: .linear(1.0))
        let dimD = NamedDimension(id: "custom.x", name: "Unit B", symbol: "a", scale: .linear(1.0))
        #expect(dimA != dimB)
        #expect(dimA != dimC)
        #expect(dimA != dimD)
    }

    // MARK: - 3. Whole-Second Date Normalization & Display / Equation Hygiene

    @Test("ConversionRecord and PinnedConversionPair normalize fractional timestamps and sanitize equations")
    func dateNormalizationAndDisplayHelpers() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let fractionalDate = Date(timeIntervalSince1970: 1_735_000_123.789)
        let expectedWholeSecond = Date(timeIntervalSince1970: 1_735_000_123.0)

        let record = Self.makeSampleRecord(timestamp: fractionalDate)
        #expect(record.timestamp == expectedWholeSecond)

        let favorite = Self.makeSampleFavorite(createdAt: fractionalDate)
        #expect(favorite.createdAt == expectedWholeSecond)

        // ISO-8601 disk round-trip preserves strict Equatable
        try env.store.saveHistoryThrowing([record])
        try env.store.saveFavoritesThrowing([favorite])
        #expect(try env.store.loadHistoryThrowing() == [record])
        #expect(try env.store.loadFavoritesThrowing() == [favorite])

        // Shared unit label & clean name helpers
        #expect(ConversionRecord.displayUnitLabel(for: "Meters (m)") == "m")
        #expect(ConversionRecord.displayUnitLabel(for: "Fluid Ounces (fl oz)") == "fl oz")
        #expect(ConversionRecord.displayUnitLabel(for: "PlainUnit") == "PlainUnit")
        #expect(ConversionRecord.displayUnitLabel(for: "Empty ()") == "Empty ()")

        #expect(ConversionRecord.displayUnitName(for: "Meters (m)") == "Meters")
        #expect(ConversionRecord.displayUnitName(for: "Fluid Ounces (fl oz)") == "Fluid Ounces")
        #expect(ConversionRecord.displayUnitName(for: "PlainUnit") == "PlainUnit")
        #expect(ConversionRecord.displayUnitName(for: "(m)") == "(m)")

        // formattedEquation collapses embedded newlines and trims values
        let messyRecord = ConversionRecord(
            category: ConversionCategory.length.rawValue,
            fromValue: "  10\r\n20\n ",
            fromUnit: "Meters (m)",
            toValue: "30\r40\u{2028}50\u{2029}",
            toUnit: "Centimeters (cm)",
            timestamp: fractionalDate
        )
        #expect(messyRecord.formattedEquation == "10 20 m = 30 40 50 cm")
        #expect(!messyRecord.formattedEquation.contains("\n"))
        #expect(!messyRecord.formattedEquation.contains("\r"))
        #expect(!messyRecord.formattedEquation.contains("\u{2028}"))
        #expect(!messyRecord.formattedEquation.contains("\u{2029}"))
    }

    // MARK: - 4. Canonical PinnedConversionPair.pairSignature

    @Test("PinnedConversionPair.pairSignature normalizes non-digitalStorage mode to SI while keeping SI vs IEC distinct")
    func canonicalPairSignature() {
        let lengthWithSI = Self.makeSampleFavorite(
            categoryRawValue: ConversionCategory.length.rawValue,
            fromUnitID: "length.m",
            toUnitID: "length.ft",
            storageModeRawValue: DigitalStorageMode.siDecimal.rawValue
        )
        let lengthWithIEC = Self.makeSampleFavorite(
            categoryRawValue: ConversionCategory.length.rawValue,
            fromUnitID: "length.m",
            toUnitID: "length.ft",
            storageModeRawValue: DigitalStorageMode.binaryIEC.rawValue
        )
        let lengthWithInvalidMode = Self.makeSampleFavorite(
            categoryRawValue: ConversionCategory.length.rawValue,
            fromUnitID: "length.m",
            toUnitID: "length.ft",
            storageModeRawValue: "CorruptMode"
        )
        let expectedLengthSig = "Length|SI (1000)|length.m->length.ft"
        #expect(lengthWithSI.pairSignature == expectedLengthSig)
        #expect(lengthWithIEC.pairSignature == expectedLengthSig)
        #expect(lengthWithInvalidMode.pairSignature == expectedLengthSig)

        let storageSI = Self.makeSampleFavorite(
            categoryRawValue: ConversionCategory.digitalStorage.rawValue,
            fromUnitID: "storage.b",
            toUnitID: "storage.B",
            storageModeRawValue: DigitalStorageMode.siDecimal.rawValue
        )
        let storageIEC = Self.makeSampleFavorite(
            categoryRawValue: ConversionCategory.digitalStorage.rawValue,
            fromUnitID: "storage.b",
            toUnitID: "storage.B",
            storageModeRawValue: DigitalStorageMode.binaryIEC.rawValue
        )
        #expect(storageSI.pairSignature == "Digital Storage|SI (1000)|storage.b->storage.B")
        #expect(storageIEC.pairSignature == "Digital Storage|IEC (1024)|storage.b->storage.B")
        #expect(storageSI.pairSignature != storageIEC.pairSignature)
    }

    // MARK: - 5. UnitConverterPreferences Canonical Bounds & Resilient Decoding

    @Test("UnitConverterPreferences clamps bounds, sanitizes storage mode, and resiliently decodes partial bad fields")
    func preferencesSanitizationAndResilientDecoding() throws {
        // Initializer sanitization
        let clampedLow = UnitConverterPreferences(
            digitalStorageModeRawValue: "invalid_mode",
            decimalPrecision: -5,
            typographyBasePx: 0.1
        )
        #expect(clampedLow.digitalStorageModeRawValue == DigitalStorageMode.siDecimal.rawValue)
        #expect(clampedLow.decimalPrecision == 0)
        #expect(clampedLow.typographyBasePx == 1.0)

        let clampedHigh = UnitConverterPreferences(
            digitalStorageModeRawValue: DigitalStorageMode.binaryIEC.rawValue,
            decimalPrecision: 99,
            typographyBasePx: 5000.0
        )
        #expect(clampedHigh.digitalStorageModeRawValue == DigitalStorageMode.binaryIEC.rawValue)
        #expect(clampedHigh.decimalPrecision == 15)
        #expect(clampedHigh.typographyBasePx == 1000.0)

        let nonFinite = UnitConverterPreferences(typographyBasePx: .nan)
        #expect(nonFinite.typographyBasePx == 16.0)
        #expect(UnitConverterPreferences.sanitizedTypographyBasePx(.infinity) == 16.0)
        #expect(UnitConverterPreferences.sanitizedTypographyBasePx(-.infinity) == 16.0)

        // Resilient decoding: one malformed field falls back to default without losing valid fields
        let mixedJSON = """
        {
            "lastSelectedCategoryRawValue": "Temperature",
            "digitalStorageModeRawValue": "IEC (1024)",
            "decimalPrecision": "not-an-int",
            "typographyBasePx": 22.0,
            "categoryUnits": {
                "Length": {
                    "fromUnitID": "length.km",
                    "toUnitID": "length.mi"
                }
            }
        }
        """
        let decoded = try JSONDecoder().decode(UnitConverterPreferences.self, from: Data(mixedJSON.utf8))
        #expect(decoded.lastSelectedCategoryRawValue == "Temperature")
        #expect(decoded.digitalStorageModeRawValue == DigitalStorageMode.binaryIEC.rawValue)
        #expect(decoded.decimalPrecision == 2)
        #expect(decoded.typographyBasePx == 22.0)
        #expect(decoded.categoryUnits["Length"] == CategoryUnitPreference(fromUnitID: "length.km", toUnitID: "length.mi"))

        // Out-of-bounds values in JSON are also clamped during decode
        let outOfBoundsJSON = """
        {
            "digitalStorageModeRawValue": "BogusMode",
            "decimalPrecision": 42,
            "typographyBasePx": 99999.0
        }
        """
        let decodedClamped = try JSONDecoder().decode(UnitConverterPreferences.self, from: Data(outOfBoundsJSON.utf8))
        #expect(decodedClamped.digitalStorageModeRawValue == DigitalStorageMode.siDecimal.rawValue)
        #expect(decodedClamped.decimalPrecision == 15)
        #expect(decodedClamped.typographyBasePx == 1000.0)
    }

    // MARK: - 6. Lossy Decoding & Quarantine Behavior

    @Test("Lossy decoding preserves valid entries on partial corruption with 0o600 backup copy and moves fully corrupt files")
    func lossyDecodingAndQuarantine() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        try FileManager.default.createDirectory(at: env.directoryURL, withIntermediateDirectories: true)

        // A. Partial history corruption: 1 valid + 1 corrupt element
        let validRecordID = UUID()
        let partialHistoryJSON = """
        [
            {
                "id": "\(validRecordID.uuidString)",
                "category": "Length",
                "fromValue": "2",
                "fromUnit": "Meters (m)",
                "toValue": "200",
                "toUnit": "Centimeters (cm)",
                "timestamp": "2026-01-15T10:30:00Z",
                "fromUnitID": "length.m",
                "toUnitID": "length.cm"
            },
            {
                "broken": true
            }
        ]
        """
        try Data(partialHistoryJSON.utf8).write(to: env.store.historyFileURL)

        let loadedHistory = try env.store.loadHistoryThrowing()
        #expect(loadedHistory.count == 1)
        #expect(loadedHistory[0].id == validRecordID)
        // Original file stays in place (copyOnly = true)
        #expect(FileManager.default.fileExists(atPath: env.store.historyFileURL.path))
        let historyBackups = try env.quarantineBackups(withPrefix: "history.corrupt-")
        #expect(historyBackups.count == 1)
        #expect(try Self.posixPermissions(at: try #require(historyBackups.first)) == 0o600)

        // B. Partial favorites corruption: 1 valid + 1 corrupt element
        let validFavID = UUID()
        let partialFavoritesJSON = """
        [
            {
                "id": "\(validFavID.uuidString)",
                "categoryRawValue": "Length",
                "fromUnitID": "length.m",
                "toUnitID": "length.ft",
                "fromUnitName": "Meters (m)",
                "toUnitName": "Feet (ft)",
                "fromSymbol": "m",
                "toSymbol": "ft",
                "storageModeRawValue": "SI (1000)",
                "createdAt": "2026-01-15T10:30:00Z"
            },
            {
                "invalid": 123
            }
        ]
        """
        try Data(partialFavoritesJSON.utf8).write(to: env.store.favoritesFileURL)

        let loadedFavorites = try env.store.loadFavoritesThrowing()
        #expect(loadedFavorites.count == 1)
        #expect(loadedFavorites[0].id == validFavID)
        #expect(FileManager.default.fileExists(atPath: env.store.favoritesFileURL.path))
        let favBackups = try env.quarantineBackups(withPrefix: "favorites.corrupt-")
        #expect(favBackups.count == 1)
        #expect(try Self.posixPermissions(at: try #require(favBackups.first)) == 0o600)

        // C. Completely corrupt non-JSON file is moved to quarantine and returns []
        try Data("{totally-broken-json".utf8).write(to: env.store.historyFileURL)
        #expect(try env.store.loadHistoryThrowing().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: env.store.historyFileURL.path))
        let movedBackups = try env.quarantineBackups(withPrefix: "history.corrupt-")
        #expect(movedBackups.count == 2)
        for backup in movedBackups {
            #expect(try Self.posixPermissions(at: backup) == 0o600)
        }

        // D. Non-empty array where ALL elements fail is moved to quarantine and returns []
        try Data("[{\"bad\":1},{\"bad\":2}]".utf8).write(to: env.store.favoritesFileURL)
        #expect(try env.store.loadFavoritesThrowing().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: env.store.favoritesFileURL.path))
    }

    // MARK: - 7. Transient Read Errors Do Not Quarantine or Overwrite

    @Test("Transient 0o000 read errors throw on throwing APIs and never quarantine or overwrite existing files")
    func transientReadErrorsPreserveFiles() throws {
        // Skip permission-denial assertions only if running as root (UID 0 bypasses POSIX 0o000)
        guard geteuid() != 0 else { return }

        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let initialRecord = Self.makeSampleRecord()
        let initialFavorite = Self.makeSampleFavorite()
        let initialPrefs = UnitConverterPreferences(decimalPrecision: 6, typographyBasePx: 20.0)

        try env.store.saveHistoryThrowing([initialRecord])
        try env.store.saveFavoritesThrowing([initialFavorite])
        try env.store.savePreferencesThrowing(initialPrefs)

        let originalHistoryBytes = try Data(contentsOf: env.store.historyFileURL)
        let originalFavoritesBytes = try Data(contentsOf: env.store.favoritesFileURL)
        let originalPrefsBytes = try Data(contentsOf: env.store.preferencesFileURL)

        let files = [env.store.historyFileURL, env.store.favoritesFileURL, env.store.preferencesFileURL]
        defer {
            for url in files {
                try? FileManager.default.setAttributes(
                    [.posixPermissions: NSNumber(value: Int16(0o600))],
                    ofItemAtPath: url.path
                )
            }
        }

        for url in files {
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o000))],
                ofItemAtPath: url.path
            )
        }

        // Throwing loaders must throw
        #expect(throws: Error.self) {
            _ = try env.store.loadHistoryThrowing()
        }
        #expect(throws: Error.self) {
            _ = try env.store.loadFavoritesThrowing()
        }
        #expect(throws: Error.self) {
            _ = try env.store.loadPreferencesThrowing()
        }

        // Throwing mutators must throw and refuse to overwrite
        let newRecord = Self.makeSampleRecord(fromValue: "99", toValue: "9,900")
        #expect(throws: Error.self) {
            _ = try env.store.appendHistoryRecordThrowing(newRecord)
        }
        #expect(throws: Error.self) {
            _ = try env.store.removeHistoryRecordsThrowing(ids: [initialRecord.id])
        }

        // Non-throwing loaders return empty/default without quarantining
        #expect(env.store.loadHistory().isEmpty)
        #expect(env.store.loadFavorites().isEmpty)
        #expect(env.store.loadPreferences() == .default)

        // No quarantine backups created for any of the three files
        #expect(try env.quarantineBackups(withPrefix: "history.corrupt-").isEmpty)
        #expect(try env.quarantineBackups(withPrefix: "favorites.corrupt-").isEmpty)
        #expect(try env.quarantineBackups(withPrefix: "preferences.corrupt-").isEmpty)

        // Restore permissions and confirm original bytes are completely intact
        for url in files {
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o600))],
                ofItemAtPath: url.path
            )
        }

        #expect(try Data(contentsOf: env.store.historyFileURL) == originalHistoryBytes)
        #expect(try Data(contentsOf: env.store.favoritesFileURL) == originalFavoritesBytes)
        #expect(try Data(contentsOf: env.store.preferencesFileURL) == originalPrefsBytes)
        #expect(try env.store.loadHistoryThrowing() == [initialRecord])
        #expect(try env.store.loadFavoritesThrowing() == [initialFavorite])
        #expect(try env.store.loadPreferencesThrowing() == initialPrefs)
    }

    // MARK: - 8. POSIX 0o600 Permissions & Max History Cap on Load

    @Test("Saved store files have 0o600 permissions and loadHistoryThrowing enforces maxHistoryEntries cap")
    func posixPermissionsAndLoadCap() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        try env.store.saveHistoryThrowing([Self.makeSampleRecord()])
        try env.store.saveFavoritesThrowing([Self.makeSampleFavorite()])
        try env.store.savePreferencesThrowing(UnitConverterPreferences(decimalPrecision: 4))

        #expect(try Self.posixPermissions(at: env.directoryURL) == 0o700)
        #expect(try Self.posixPermissions(at: env.store.historyFileURL) == 0o600)
        #expect(try Self.posixPermissions(at: env.store.favoritesFileURL) == 0o600)
        #expect(try Self.posixPermissions(at: env.store.preferencesFileURL) == 0o600)

        // Write an oversized 250-entry JSON directly to disk and verify loadHistoryThrowing caps to 200
        let baseDate = Date(timeIntervalSince1970: 1_735_000_000)
        let oversized: [ConversionRecord] = (0..<250).map { index in
            Self.makeSampleRecord(
                fromValue: "\(index)",
                toValue: "\(index * 100)",
                timestamp: baseDate.addingTimeInterval(Double(-index))
            )
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let oversizedData = try encoder.encode(oversized)
        try oversizedData.write(to: env.store.historyFileURL)

        let loaded = try env.store.loadHistoryThrowing()
        #expect(loaded.count == HistoryStorageService.maxHistoryEntries)
        #expect(loaded.first?.fromValue == "0")
        #expect(loaded.last?.fromValue == "199")
    }

    // MARK: - 9. Write-Failure Notification Suppression & clearAllData Legacy Cleanup

    @Test("Write failures suppress notifications, unmatched remove is a no-op, and clearAllData clears legacy UserDefaults")
    func writeFailureNotificationSuppressionAndClearAllData() throws {
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let lock = NSLock()
        var receivedCount = 0
        let expectedPath = env.store.baseDirectoryURL.path

        let names: [Notification.Name] = [
            HistoryStorageService.historyDidChangeNotification,
            HistoryStorageService.favoritesDidChangeNotification,
            HistoryStorageService.preferencesDidChangeNotification
        ]
        let observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { notification in
                guard notification.userInfo?[HistoryStorageService.storePathUserInfoKey] as? String == expectedPath else {
                    return
                }
                lock.withLock {
                    receivedCount += 1
                }
            }
        }
        defer {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        // Seed history with 1 record, then verify removing an unmatched ID does not notify
        let existing = Self.makeSampleRecord()
        try env.store.saveHistoryThrowing([existing])
        lock.withLock { receivedCount = 0 }

        let afterUnmatchedRemove = env.store.removeHistoryRecords(ids: [UUID()])
        #expect(afterUnmatchedRemove == [existing])
        #expect(lock.withLock { receivedCount } == 0)

        // Force write failure by placing directories at favoritesFileURL and preferencesFileURL
        try FileManager.default.createDirectory(at: env.store.favoritesFileURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: env.store.preferencesFileURL, withIntermediateDirectories: true)

        env.store.saveFavorites([Self.makeSampleFavorite()])
        env.store.savePreferences(UnitConverterPreferences(decimalPrecision: 5))
        #expect(lock.withLock { receivedCount } == 0)

        // Force write failure for removeHistoryRecords by making directory read-only (when non-root)
        if geteuid() != 0 {
            try FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o500))],
                ofItemAtPath: env.directoryURL.path
            )
            defer {
                try? FileManager.default.setAttributes(
                    [.posixPermissions: NSNumber(value: Int16(0o700))],
                    ofItemAtPath: env.directoryURL.path
                )
            }
            let afterFailedRemove = env.store.removeHistoryRecords(ids: [existing.id])
            #expect(afterFailedRemove == [existing])
            #expect(lock.withLock { receivedCount } == 0)
        }

        // Clean up directory obstacles before testing clearAllData + legacy UserDefaults
        try? FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o700))],
            ofItemAtPath: env.directoryURL.path
        )
        try? FileManager.default.removeItem(at: env.store.favoritesFileURL)
        try? FileManager.default.removeItem(at: env.store.preferencesFileURL)
        try? FileManager.default.removeItem(at: env.store.historyFileURL)

        // Populate legacy UserDefaults BEFORE history.json exists, then call clearAllData()
        let defaults = try #require(env.makeLegacyDefaults())
        let legacyRecord = Self.makeSampleRecord(fromValue: "77", toValue: "7,700")
        defaults.set(try JSONEncoder().encode([legacyRecord]), forKey: env.legacyHistoryKey)
        #expect(defaults.data(forKey: env.legacyHistoryKey) != nil)

        env.store.clearAllData()
        #expect(defaults.data(forKey: env.legacyHistoryKey) == nil)
        #expect(try env.store.loadHistoryThrowing().isEmpty)
    }

    // MARK: - 10. Consecutive Duplicate Matching & Notification originID

    @Test("isConsecutiveDuplicate compares unit IDs with legacy name fallback and notifications forward originID")
    func consecutiveDuplicateHelperAndOriginID() throws {
        // Matching by unit IDs even if display name wording differs
        let latestWithIDs = Self.makeSampleRecord(
            fromUnit: "Meters (m)",
            toUnit: "Feet (ft)",
            fromUnitID: "length.m",
            toUnitID: "length.ft"
        )
        let sameIDsDifferentDisplay = Self.makeSampleRecord(
            fromUnit: "Metres (m)",
            toUnit: "Foot (ft)",
            fromUnitID: "length.m",
            toUnitID: "length.ft"
        )
        let differentIDsSameDisplay = Self.makeSampleRecord(
            fromUnit: "Meters (m)",
            toUnit: "Feet (ft)",
            fromUnitID: "length.km",
            toUnitID: "length.ft"
        )
        #expect(HistoryStorageService.isConsecutiveDuplicate(sameIDsDifferentDisplay, of: latestWithIDs))
        #expect(!HistoryStorageService.isConsecutiveDuplicate(differentIDsSameDisplay, of: latestWithIDs))

        // Legacy fallback when IDs are nil
        let legacyLatest = Self.makeSampleRecord(
            fromUnit: "Meters (m)",
            toUnit: "Feet (ft)",
            fromUnitID: nil,
            toUnitID: nil
        )
        let legacyMatch = Self.makeSampleRecord(
            fromUnit: "Meters (m)",
            toUnit: "Feet (ft)",
            fromUnitID: nil,
            toUnitID: nil
        )
        let legacyDifferent = Self.makeSampleRecord(
            fromUnit: "Meters (m)",
            toUnit: "Inches (in)",
            fromUnitID: nil,
            toUnitID: nil
        )
        #expect(HistoryStorageService.isConsecutiveDuplicate(legacyMatch, of: legacyLatest))
        #expect(!HistoryStorageService.isConsecutiveDuplicate(legacyDifferent, of: legacyLatest))

        // Notification originID forwarding
        let env = IsolatedUnitStoreEnv.create()
        defer { env.cleanup() }

        let expectedPath = env.store.baseDirectoryURL.path
        let origin = UUID()
        let lock = NSLock()
        var capturedOrigins: [Notification.Name: UUID?] = [:]

        let names: [Notification.Name] = [
            HistoryStorageService.historyDidChangeNotification,
            HistoryStorageService.favoritesDidChangeNotification,
            HistoryStorageService.preferencesDidChangeNotification
        ]
        let observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { notification in
                guard notification.userInfo?[HistoryStorageService.storePathUserInfoKey] as? String == expectedPath else {
                    return
                }
                let receivedOrigin = notification.userInfo?[HistoryStorageService.originIDUserInfoKey] as? UUID
                lock.withLock {
                    capturedOrigins[name] = receivedOrigin
                }
            }
        }
        defer {
            for observer in observers {
                NotificationCenter.default.removeObserver(observer)
            }
        }

        _ = try env.store.appendHistoryRecordThrowing(latestWithIDs, originID: origin)
        try env.store.saveFavoritesThrowing([Self.makeSampleFavorite()], originID: origin)
        try env.store.savePreferencesThrowing(UnitConverterPreferences(decimalPrecision: 3), originID: origin)

        let captured = lock.withLock { capturedOrigins }
        #expect(captured[HistoryStorageService.historyDidChangeNotification] == origin)
        #expect(captured[HistoryStorageService.favoritesDidChangeNotification] == origin)
        #expect(captured[HistoryStorageService.preferencesDidChangeNotification] == origin)

        // When originID is nil, originIDUserInfoKey is not populated
        try env.store.savePreferencesThrowing(UnitConverterPreferences(decimalPrecision: 4))
        let afterNilOrigin = lock.withLock { capturedOrigins[HistoryStorageService.preferencesDidChangeNotification] }
        #expect(afterNilOrigin == .some(nil))
    }
}

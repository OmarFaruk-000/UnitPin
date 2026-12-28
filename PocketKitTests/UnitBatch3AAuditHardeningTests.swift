//
//  UnitBatch3AAuditHardeningTests.swift
//  PocketKitTests
//

import CoreGraphics
import Foundation
import Testing
@testable import PocketKitCore

@Suite("Unit Converter Batch 3A — Views Part 1 (HeroCard, CompareMatrix, GuidePopover, FavoritesPopover)")
struct UnitBatch3AAuditHardeningTests {

    // MARK: - 1. HeroCard isAllowedInput Hardening

    @Test("isAllowedInput enforces maxInputLength ceiling including multi-KB pastes")
    func isAllowedInputEnforcesLengthCeiling() {
        let exactLimit = String(repeating: "1", count: UnitExpressionParser.maxInputLength)
        let overLimitByOne = String(repeating: "1", count: UnitExpressionParser.maxInputLength + 1)
        let largePaste = String(repeating: "9", count: 10_000)
        let largeFeetInchesPaste = String(repeating: " ", count: 10_000) + "5' 11\""

        #expect(UnitConverterHeroCard.isAllowedInput(exactLimit, allowsFeetInches: false) == true)
        #expect(UnitConverterHeroCard.isAllowedInput(overLimitByOne, allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput(overLimitByOne, allowsFeetInches: true) == false)
        #expect(UnitConverterHeroCard.isAllowedInput(largePaste, allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput(largeFeetInchesPaste, allowsFeetInches: true) == false)
    }

    @Test("isAllowedInput rejects newline and line-separator characters while allowing horizontal whitespace")
    func isAllowedInputRejectsNewlinesAndAllowsHorizontalWhitespace() {
        // Rejected line breaks in numeric/expression inputs
        #expect(UnitConverterHeroCard.isAllowedInput("100\n200", allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("100\r200", allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("100\r\n200", allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("100\u{2028}200", allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("100\u{2029}200", allowsFeetInches: false) == false)

        // Rejected line breaks even around otherwise-valid feet-and-inches inputs
        #expect(UnitConverterHeroCard.isAllowedInput("5' 11\"\n", allowsFeetInches: true) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("\r5 ft 11 in", allowsFeetInches: true) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("5 ft\u{2028}11 in", allowsFeetInches: true) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("5 ft 11 in\u{2029}", allowsFeetInches: true) == false)

        // Allowed horizontal whitespace: ASCII space, tab, and NBSP
        #expect(UnitConverterHeroCard.isAllowedInput("100 + \t25", allowsFeetInches: false) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("100\u{00A0}+\u{00A0}25", allowsFeetInches: false) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("5'\u{00A0}11\"", allowsFeetInches: true) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("5 ft 11 in", allowsFeetInches: true) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("5\tft\t11\tin", allowsFeetInches: true) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("6 feet 2 inches", allowsFeetInches: true) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("5\u{2019}\u{00A0}11\u{201D}", allowsFeetInches: true) == true)
    }

    @Test("isAllowedInput rejects feet-and-inches when disabled and preserves valid math/scientific expressions")
    func isAllowedInputPreservesExpressionsAndFeetInchesGate() {
        #expect(UnitConverterHeroCard.isAllowedInput("5' 11\"", allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("5'\u{00A0}11\"", allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("5 ft 11 in", allowsFeetInches: false) == false)
        #expect(UnitConverterHeroCard.isAllowedInput("6 feet 2 inches", allowsFeetInches: false) == false)

        #expect(UnitConverterHeroCard.isAllowedInput("1.5e-3", allowsFeetInches: false) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("(100 + 25) * 2", allowsFeetInches: false) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("2^10 / 4", allowsFeetInches: false) == true)
        #expect(UnitConverterHeroCard.isAllowedInput("", allowsFeetInches: false) == true)
    }

    // MARK: - 2. HeroCard formattedTypographyBaseLabel Safety

    @Test("formattedTypographyBaseLabel formats finite positive values and guards non-finite or extreme inputs")
    func formattedTypographyBaseLabelHandlesNormalAndExtremeValues() {
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(16.0) == "16 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(14.0) == "14 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(16.5) == "16.5 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(18.25) == "18.2 px")

        // Non-finite, non-positive, and Int-overflow values fall back safely without trapping
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(.nan) == "16 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(.infinity) == "16 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(-.infinity) == "16 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(1e30) == "16 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(0.0) == "16 px")
        #expect(UnitConverterHeroCard.formattedTypographyBaseLabel(-16.0) == "16 px")
    }

    // MARK: - 3. CompareMatrix Alias, Greek Mu, and Temperature Symbol Matching

    @Test("UnitCompareMatrixView.matchesFilter matches unit aliases across categories")
    func compareMatrixMatchesAliases() throws {
        let micrograms = try #require(ConversionCategory.weight.units().first { $0.id == "weight.ug" })
        let kmh = try #require(ConversionCategory.speed.units().first { $0.id == "speed.kmh" })
        let squareMeters = try #require(ConversionCategory.area.units().first { $0.id == "area.m2" })
        let mmhg = try #require(ConversionCategory.pressure.units().first { $0.id == "pressure.mmhg" })

        #expect(UnitCompareMatrixView.matchesFilter(micrograms, query: "mcg") == true)
        #expect(UnitCompareMatrixView.matchesFilter(micrograms, query: "MCG") == true)
        #expect(UnitCompareMatrixView.matchesFilter(kmh, query: "kph") == true)
        #expect(UnitCompareMatrixView.matchesFilter(squareMeters, query: "sqm") == true)
        #expect(UnitCompareMatrixView.matchesFilter(mmhg, query: "torr") == true)

        #expect(UnitCompareMatrixView.matchesFilter(micrograms, query: "torr") == false)
        #expect(UnitCompareMatrixView.matchesFilter(kmh, query: "mcg") == false)
        #expect(UnitCompareMatrixView.matchesFilter(squareMeters, query: "kelvin") == false)
        #expect(UnitCompareMatrixView.matchesFilter(mmhg, query: "   ") == true)
    }

    @Test("UnitCompareMatrixView.matchesFilter folds Greek mu and temperature Unicode symbols")
    func compareMatrixMatchesGreekMuAndTemperatureSymbols() throws {
        let micrometers = try #require(ConversionCategory.length.units().first { $0.id == "length.um" })
        let micrograms = try #require(ConversionCategory.weight.units().first { $0.id == "weight.ug" })
        let celsius = try #require(ConversionCategory.temperature.units().first { $0.id == "temp.c" })
        let fahrenheit = try #require(ConversionCategory.temperature.units().first { $0.id == "temp.f" })
        let kelvin = try #require(ConversionCategory.temperature.units().first { $0.id == "temp.k" })

        // Greek small letter mu (U+03BC) matches micro sign (U+00B5) units
        #expect(UnitCompareMatrixView.matchesFilter(micrometers, query: "\u{03BC}m") == true)
        #expect(UnitCompareMatrixView.matchesFilter(micrograms, query: "\u{03BC}g") == true)
        #expect(UnitCompareMatrixView.matchesFilter(micrometers, query: "\u{00B5}m") == true)

        // Precomposed temperature symbols and masculine ordinal degree symbol
        #expect(UnitCompareMatrixView.matchesFilter(celsius, query: "℃") == true)
        #expect(UnitCompareMatrixView.matchesFilter(celsius, query: "ºC") == true)
        #expect(UnitCompareMatrixView.matchesFilter(fahrenheit, query: "℉") == true)
        #expect(UnitCompareMatrixView.matchesFilter(fahrenheit, query: "ºf") == true)

        // Cross-check non-matches
        #expect(UnitCompareMatrixView.matchesFilter(celsius, query: "℉") == false)
        #expect(UnitCompareMatrixView.matchesFilter(fahrenheit, query: "℃") == false)
        #expect(UnitCompareMatrixView.matchesFilter(kelvin, query: "℃") == false)
        #expect(UnitCompareMatrixView.matchesFilter(micrometers, query: "\u{03BC}g") == false)
    }

    // MARK: - 4. GuidePopover Deterministic Sheet Sizing

    @Test("UnitGuidePopoverView.computeSheetSize produces deterministic clamped bounds without shrinking")
    func guidePopoverComputeSheetSizeIsDeterministicAndClamped() {
        let standardParent = CGSize(width: 1440, height: 900)
        let firstStandard = UnitGuidePopoverView.computeSheetSize(forParentSize: standardParent)
        let secondStandard = UnitGuidePopoverView.computeSheetSize(forParentSize: standardParent)
        #expect(firstStandard == secondStandard)
        #expect(firstStandard == CGSize(width: 772, height: 702))

        let minimumParent = CGSize(width: 960, height: 600)
        let minimumSheet = UnitGuidePopoverView.computeSheetSize(forParentSize: minimumParent)
        #expect(minimumSheet == CGSize(width: 640, height: 540))

        // Very small window still clamps to safe minimum dimensions
        let tinySheet = UnitGuidePopoverView.computeSheetSize(forParentSize: CGSize(width: 400, height: 400))
        #expect(tinySheet == CGSize(width: 620, height: 540))

        // Large display clamps within maximum width/height ceilings
        let largeSheet = UnitGuidePopoverView.computeSheetSize(forParentSize: CGSize(width: 2560, height: 1600))
        #expect(largeSheet == CGSize(width: 803, height: 730))

        // Nil, zero, negative, and non-finite inputs fall back to default size
        let defaultSize = CGSize(width: 740, height: 670)
        #expect(UnitGuidePopoverView.computeSheetSize(forParentSize: nil) == defaultSize)
        #expect(UnitGuidePopoverView.computeSheetSize(forParentSize: CGSize(width: CGFloat.nan, height: 900)) == defaultSize)
        #expect(UnitGuidePopoverView.computeSheetSize(forParentSize: CGSize(width: 1440, height: CGFloat.infinity)) == defaultSize)
        #expect(UnitGuidePopoverView.computeSheetSize(forParentSize: CGSize(width: 0, height: 600)) == defaultSize)
        #expect(UnitGuidePopoverView.computeSheetSize(forParentSize: CGSize(width: -960, height: 600)) == defaultSize)
    }

    // MARK: - 5. ConversionRecord.displayUnitName Parity

    @Test("ConversionRecord.displayUnitName strips trailing unit symbols cleanly for CompareMatrix and FavoritesPopover")
    func displayUnitNameStripsTrailingSymbolCleanly() {
        #expect(ConversionRecord.displayUnitName(for: "Kilometers (km)") == "Kilometers")
        #expect(ConversionRecord.displayUnitName(for: "Micrometers (µm)") == "Micrometers")
        #expect(ConversionRecord.displayUnitName(for: "Celsius (°C)") == "Celsius")
        #expect(ConversionRecord.displayUnitName(for: "Gigabytes (GB)") == "Gigabytes")
        #expect(ConversionRecord.displayUnitName(for: "  Feet (ft)  ") == "Feet")
        #expect(ConversionRecord.displayUnitName(for: "Plain Unit") == "Plain Unit")
        #expect(ConversionRecord.displayUnitName(for: "(m)") == "(m)")
    }
}

//
//  UnitBatch1BAuditHardeningTests.swift
//  PocketKitTests
//

import Foundation
import Testing
@testable import PocketKitCore

@Suite("Unit Converter Batch 1B — Conversion Math, Expression, Formula & Query Services")
struct UnitBatch1BAuditHardeningTests {

    private func unit(id: String, in category: ConversionCategory, mode: DigitalStorageMode = .siDecimal) throws -> NamedDimension {
        try #require(category.units(mode: mode).first(where: { $0.id == id }))
    }

    // MARK: - 1. UnitConversionService Overflow/Underflow Safety & Identity Normalization

    @Test("Linear conversion avoids intermediate overflow for 1e300 PB -> TB")
    func linearConversionPreventsIntermediateOverflow() throws {
        let pb = try unit(id: "storage.pb_si", in: .digitalStorage, mode: .siDecimal)
        let tb = try unit(id: "storage.tb_si", in: .digitalStorage, mode: .siDecimal)

        let converted = UnitConversionService.shared.convert(value: 1e300, from: pb, to: tb)
        #expect(converted.isFinite)
        #expect(abs(converted - 1e303) / 1e303 < 1e-12)
    }

    @Test("Linear conversion avoids intermediate underflow for 1e-305 nm -> µm and 1e-316 nm -> µm")
    func linearConversionPreventsIntermediateUnderflow() throws {
        let nm = try unit(id: "length.nm", in: .length)
        let um = try unit(id: "length.um", in: .length)

        let tinyNormal = UnitConversionService.shared.convert(value: 1e-305, from: nm, to: um)
        #expect(tinyNormal.isFinite)
        #expect(tinyNormal > 0.0)
        #expect(abs(tinyNormal - 1e-308) / 1e-308 < 1e-12)

        let extremeSubnormal = UnitConversionService.shared.convert(value: 1e-316, from: nm, to: um)
        #expect(extremeSubnormal.isFinite)
        #expect(extremeSubnormal > 0.0)
    }

    @Test("Identity conversion normalizes -0.0 to +0.0 and preserves non-finite values")
    func identityConversionNormalizesNegativeZeroAndPreservesNonFinite() throws {
        let meters = try unit(id: "length.m", in: .length)

        let negZero = UnitConversionService.shared.convert(value: -0.0, from: meters, to: meters)
        #expect(negZero == 0.0)
        #expect(negZero.sign == .plus)

        let nanValue = UnitConversionService.shared.convert(value: .nan, from: meters, to: meters)
        #expect(nanValue.isNaN)

        let infValue = UnitConversionService.shared.convert(value: .infinity, from: meters, to: meters)
        #expect(infValue.isInfinite && infValue > 0)

        let negInfValue = UnitConversionService.shared.convert(value: -.infinity, from: meters, to: meters)
        #expect(negInfValue.isInfinite && negInfValue < 0)
    }

    @Test("Linear conversion normalizes -0.0 to +0.0 and handles invalid scale factors safely")
    func linearConversionZeroAndInvalidScaleGuards() throws {
        let meters = try unit(id: "length.m", in: .length)
        let km = try unit(id: "length.km", in: .length)

        let negZeroConverted = UnitConversionService.shared.convert(value: -0.0, from: meters, to: km)
        #expect(negZeroConverted == 0.0)
        #expect(negZeroConverted.sign == .plus)

        let badUnit = NamedDimension(id: "custom.bad", name: "Bad", symbol: "bad", scale: .linear(0.0), aliases: [])
        let nanFromBad = UnitConversionService.shared.convert(value: 10.0, from: badUnit, to: meters)
        #expect(nanFromBad.isNaN)
    }

    @Test("Typography base px clamps positive outliers while preserving non-positive fallback to 16 px")
    func typographyBasePxClampingAndFallback() throws {
        let rem = try unit(id: "typo.rem", in: .typography)
        let px = try unit(id: "typo.px", in: .typography)

        // Positive values above 1000 clamp to 1000 px
        let clampedHigh = UnitConversionService.shared.convert(value: 1.0, from: rem, to: px, typographyBasePx: 5_000.0)
        #expect(abs(clampedHigh - 1_000.0) < 1e-12)

        // Positive values below 1.0 clamp to 1.0 px
        let clampedLow = UnitConversionService.shared.convert(value: 1.0, from: rem, to: px, typographyBasePx: 0.25)
        #expect(abs(clampedLow - 1.0) < 1e-12)

        // Non-positive and non-finite fall back to 16.0 px
        let fallbackZero = UnitConversionService.shared.convert(value: 1.0, from: rem, to: px, typographyBasePx: 0.0)
        let fallbackNegative = UnitConversionService.shared.convert(value: 1.0, from: rem, to: px, typographyBasePx: -12.0)
        let fallbackNaN = UnitConversionService.shared.convert(value: 1.0, from: rem, to: px, typographyBasePx: .nan)
        #expect(abs(fallbackZero - 16.0) < 1e-12)
        #expect(abs(fallbackNegative - 16.0) < 1e-12)
        #expect(abs(fallbackNaN - 16.0) < 1e-12)
    }

    // MARK: - 2. UnitConversionService Temperature Exactness

    @Test("Absolute zero converts to exact -459.67 °F and -273.15 °C without IEEE-754 tail noise")
    func absoluteZeroTemperatureExactness() throws {
        let kelvin = try unit(id: "temp.k", in: .temperature)
        let celsius = try unit(id: "temp.c", in: .temperature)
        let fahrenheit = try unit(id: "temp.f", in: .temperature)

        let zeroKToF = UnitConversionService.shared.convert(value: 0.0, from: kelvin, to: fahrenheit)
        let zeroKToC = UnitConversionService.shared.convert(value: 0.0, from: kelvin, to: celsius)

        #expect(zeroKToF == -459.67)
        #expect(zeroKToC == -273.15)
        #expect(UnitConversionService.shared.formatValue(zeroKToF, decimalPrecision: 15) == "-459.67")
        #expect(UnitConversionService.shared.formatValue(zeroKToC, decimalPrecision: 15) == "-273.15")
    }

    // MARK: - 3. UnitConversionService.formatValue Bounded Precision & Thread Safety

    @Test("formatValue clamps extreme decimalPrecision safely and formats accurately under concurrency")
    func formatValueClampsExtremePrecisionAndIsThreadSafe() async {
        let service = UnitConversionService.shared

        // Extreme high precision should clamp cleanly to 15 without crashing or hanging
        let highPrecision = service.formatValue(1_234.5, decimalPrecision: 100_000)
        #expect(highPrecision == "1,234.5")

        // Negative precision clamps cleanly to 0
        let lowPrecision = service.formatValue(12.75, decimalPrecision: -999)
        #expect(lowPrecision == "13")

        // Scientific notation with extreme precision clamps to 15
        let sciExtreme = service.formatValue(1e15, decimalPrecision: 10_000)
        #expect(sciExtreme == "1.00e+15")

        // Concurrent calls across many precisions and values
        await withTaskGroup(of: Bool.self) { group in
            for worker in 0..<24 {
                group.addTask {
                    for iteration in 0..<40 {
                        let precision = (worker + iteration) % 18 - 1 // -1...16
                        let decimalOut = service.formatValue(12_345.6789, decimalPrecision: precision)
                        let sciOut = service.formatValue(2.5e14, decimalPrecision: precision)
                        if decimalOut.isEmpty || !sciOut.contains("e") {
                            return false
                        }
                    }
                    return true
                }
            }

            var allSucceeded = true
            for await passed in group {
                if !passed {
                    allSucceeded = false
                }
            }
            #expect(allSucceeded)
        }
    }

    // MARK: - 4. UnitExpressionParser Hardening

    @Test("UnitExpressionParser rejects inputs exceeding maxInputLength across all entry points")
    func expressionParserEnforcesMaxInputLength() {
        let overLimitExpr = String(repeating: "1+", count: (UnitExpressionParser.maxInputLength / 2) + 2) + "1"
        #expect(overLimitExpr.count > UnitExpressionParser.maxInputLength)

        #expect(throws: ExpressionParseError.invalidSyntax("Input exceeds maximum length")) {
            try UnitExpressionParser.evaluate(overLimitExpr)
        }
        #expect(UnitExpressionParser.parseValue(overLimitExpr) == nil)
        #expect(UnitExpressionParser.isExpression(overLimitExpr) == false)

        let overLimitFeetInches = String(repeating: "1", count: UnitExpressionParser.maxInputLength) + "' 2\""
        #expect(UnitExpressionParser.parseFeetAndInches(overLimitFeetInches) == nil)
        #expect(UnitExpressionParser.canonicalFeetAndInchesQuoteString(overLimitFeetInches) == nil)
    }

    @Test("UnitExpressionParser parses NBSP whitespace in feet-and-inches input")
    func expressionParserHandlesNBSPInFeetAndInches() throws {
        let nbspInput = "5'\u{00A0}11\""
        let parsed = try #require(UnitExpressionParser.parseFeetAndInches(nbspInput))
        #expect(abs(parsed - (5.0 + 11.0 / 12.0)) < 1e-12)
        #expect(UnitExpressionParser.canonicalFeetAndInchesQuoteString(nbspInput) == "5' 11\"")
        #expect(UnitExpressionParser.isExpression(nbspInput) == true)

        let nbspWords = "6\u{00A0}ft\u{00A0}3.5\u{00A0}in"
        let parsedWords = try #require(UnitExpressionParser.parseFeetAndInches(nbspWords))
        #expect(abs(parsedWords - (6.0 + 3.5 / 12.0)) < 1e-12)
    }

    @Test("UnitExpressionParser.isExpression single-pass behavior matches plain numbers, expressions, and feet-inches")
    func expressionParserSinglePassIsExpressionParity() {
        #expect(UnitExpressionParser.isExpression("42") == false)
        #expect(UnitExpressionParser.isExpression("-42.5") == false)
        #expect(UnitExpressionParser.isExpression("+1,000") == false)
        #expect(UnitExpressionParser.isExpression("1 / 0") == false)
        #expect(UnitExpressionParser.isExpression("1e308 * 10") == false)
        #expect(UnitExpressionParser.isExpression("(1 + 2") == false)

        #expect(UnitExpressionParser.isExpression("2 + 3 * 4") == true)
        #expect(UnitExpressionParser.isExpression("(10 + 5) / 3") == true)
        #expect(UnitExpressionParser.isExpression("2^10") == true)
        #expect(UnitExpressionParser.isExpression("5' 11\"") == true)
    }

    @Test("canonicalFeetAndInchesQuoteString rejects absurdly huge feet or inches values above 1e15")
    func canonicalFeetAndInchesRejectsHugeValues() {
        #expect(UnitExpressionParser.canonicalFeetAndInchesQuoteString("10000000000000000' 2\"") == nil) // 1e16
        #expect(UnitExpressionParser.canonicalFeetAndInchesQuoteString("5' 10000000000000000\"") == nil) // 1e16
        #expect(UnitExpressionParser.canonicalFeetAndInchesQuoteString("1000000000000000' 0\"") == "1000000000000000' 0\"") // 1e15 boundary allowed
    }

    // MARK: - 5. UnitFormulaAndCompoundService Hardening

    @Test("Reverse-conversion inverse formula yields exact clean divisors for in -> ft and ft -> yd")
    func formulaDirectReverseConversionExactInverse() throws {
        let inch = try unit(id: "length.in", in: .length)
        let ft = try unit(id: "length.ft", in: .length)
        let yd = try unit(id: "length.yd", in: .length)

        let inToFt = UnitFormulaAndCompoundService.shared.formula(from: inch, to: ft)
        #expect(inToFt.formula == "Divide by 12")

        let ftToYd = UnitFormulaAndCompoundService.shared.formula(from: ft, to: yd)
        #expect(ftToYd.formula == "Divide by 3")
    }

    @Test("compoundReadout handles boundary values cleanly without integer overflow")
    func compoundReadoutBoundarySafety() throws {
        let ft = try unit(id: "length.ft", in: .length)
        let lb = try unit(id: "weight.lb", in: .weight)
        let sec = try unit(id: "time.s", in: .time)

        // Just below upper bounds with rounding carry into 1,000,000
        let nearMaxLengthCarry = try #require(
            UnitFormulaAndCompoundService.shared.compoundReadout(value: 999_999.9999, unit: ft, category: .length)
        )
        #expect(nearMaxLengthCarry.formatted == "1000000 ft 0 in")

        let nearMaxLength = try #require(
            UnitFormulaAndCompoundService.shared.compoundReadout(value: 999_999.999, unit: ft, category: .length)
        )
        #expect(nearMaxLength.formatted == "999999 ft 11.99 in")

        let nearMaxWeightCarry = try #require(
            UnitFormulaAndCompoundService.shared.compoundReadout(value: 999_999.9999, unit: lb, category: .weight)
        )
        #expect(nearMaxWeightCarry.formatted == "1000000 lb 0 oz")

        let nearMaxWeight = try #require(
            UnitFormulaAndCompoundService.shared.compoundReadout(value: 999_999.999, unit: lb, category: .weight)
        )
        #expect(nearMaxWeight.formatted == "999999 lb 15.98 oz")

        let nearMaxTime = try #require(
            UnitFormulaAndCompoundService.shared.compoundReadout(value: 3_155_695_199.0, unit: sec, category: .time)
        )
        #expect(nearMaxTime.label == "Duration")
        #expect(nearMaxTime.formatted.hasPrefix("36524d "))

        // At/above upper bounds or non-finite -> nil
        #expect(UnitFormulaAndCompoundService.shared.compoundReadout(value: 1_000_000.0, unit: ft, category: .length) == nil)
        #expect(UnitFormulaAndCompoundService.shared.compoundReadout(value: 1_000_000.0, unit: lb, category: .weight) == nil)
        #expect(UnitFormulaAndCompoundService.shared.compoundReadout(value: 3_155_695_200.0, unit: sec, category: .time) == nil)
        #expect(UnitFormulaAndCompoundService.shared.compoundReadout(value: .infinity, unit: sec, category: .time) == nil)
        #expect(UnitFormulaAndCompoundService.shared.compoundReadout(value: .nan, unit: ft, category: .length) == nil)
    }

    // MARK: - 6. UnitQueryParser Hardening

    @Test("UnitQueryParser enforces maxQueryLength in both parse and searchUnits")
    func queryParserEnforcesMaxQueryLength() {
        let overLimitQuery = String(repeating: "a", count: UnitQueryParser.maxQueryLength + 1)
        #expect(UnitQueryParser.parse(overLimitQuery) == nil)
        #expect(UnitQueryParser.searchUnits(matching: overLimitQuery).isEmpty)

        let overLimitConversion = "10 m to " + String(repeating: "f", count: UnitQueryParser.maxQueryLength)
        #expect(UnitQueryParser.parse(overLimitConversion) == nil)
    }

    @Test("UnitQueryParser normalizes ℃, ℉, curly quotes, and Greek mu while preserving angle primes ′ and ″")
    func queryParserUnicodeNormalizationAndAnglePrimePreservation() throws {
        // 25℃ to ℉
        let tempMatch = try #require(UnitQueryParser.parse("25℃ to ℉"))
        #expect(tempMatch.category == .temperature)
        #expect(tempMatch.fromUnit.id == "temp.c")
        #expect(tempMatch.toUnit?.id == "temp.f")
        #expect(abs((tempMatch.convertedValue ?? .nan) - 77.0) < 1e-12)

        // 6’ to m (curly single quote -> feet)
        let feetMatch = try #require(UnitQueryParser.parse("6\u{2019} to m"))
        #expect(feetMatch.category == .length)
        #expect(feetMatch.fromUnit.id == "length.ft")
        #expect(feetMatch.toUnit?.id == "length.m")
        #expect(abs((feetMatch.convertedValue ?? .nan) - 1.8288) < 1e-12)

        // 12” to cm (curly double quote -> inches)
        let inchesMatch = try #require(UnitQueryParser.parse("12\u{201D} to cm"))
        #expect(inchesMatch.category == .length)
        #expect(inchesMatch.fromUnit.id == "length.in")
        #expect(inchesMatch.toUnit?.id == "length.cm")
        #expect(abs((inchesMatch.convertedValue ?? .nan) - 30.48) < 1e-12)

        // 10 μm to mm (Greek mu -> micro sign)
        let microMatch = try #require(UnitQueryParser.parse("10 \u{03BC}m to mm"))
        #expect(microMatch.category == .length)
        #expect(microMatch.fromUnit.id == "length.um")
        #expect(microMatch.toUnit?.id == "length.mm")
        #expect(abs((microMatch.convertedValue ?? .nan) - 0.01) < 1e-12)

        // Angle arcminutes ′ (U+2032) and arcseconds ″ (U+2033) preserved untouched
        let arcminMatch = try #require(UnitQueryParser.parse("60\u{2032} to °"))
        #expect(arcminMatch.category == .angle)
        #expect(arcminMatch.fromUnit.id == "angle.arcmin")
        #expect(arcminMatch.toUnit?.id == "angle.deg")
        #expect(abs((arcminMatch.convertedValue ?? .nan) - 1.0) < 1e-12)

        let arcsecMatch = try #require(UnitQueryParser.parse("3600\u{2033} to °"))
        #expect(arcsecMatch.category == .angle)
        #expect(arcsecMatch.fromUnit.id == "angle.arcsec")
        #expect(arcsecMatch.toUnit?.id == "angle.deg")
        #expect(abs((arcsecMatch.convertedValue ?? .nan) - 1.0) < 1e-12)
    }

    @Test("UnitQueryParser.searchUnits normalizes exponents, degrees, slashes, ℃, and dotted abbreviations")
    func queryParserSearchUnitsNormalizationAndAliases() {
        #expect(UnitQueryParser.searchUnits(matching: "m^2").contains { $0.category == .area && $0.unit.id == "area.m2" })
        #expect(UnitQueryParser.searchUnits(matching: "ft^3").contains { $0.category == .volume && $0.unit.id == "volume.ft3" })
        #expect(UnitQueryParser.searchUnits(matching: "° C").contains { $0.category == .temperature && $0.unit.id == "temp.c" })
        #expect(UnitQueryParser.searchUnits(matching: "MB / s").contains { $0.category == .dataTransfer && $0.unit.id == "rate.MBps" })
        #expect(UnitQueryParser.searchUnits(matching: "℃").contains { $0.category == .temperature && $0.unit.id == "temp.c" })
        #expect(UnitQueryParser.searchUnits(matching: "sq. ft").contains { $0.category == .area && $0.unit.id == "area.ft2" })
        #expect(UnitQueryParser.searchUnits(matching: "fl. oz").contains { $0.category == .volume && $0.unit.id == "volume.floz" })
    }

    @Test("UnitQueryParser parses dotted area/volume abbreviations and UK volume aliases")
    func queryParserDottedAndUKVolumeAliases() throws {
        let areaMatch = try #require(UnitQueryParser.parse("100 sq. ft to sq. m"))
        #expect(areaMatch.category == .area)
        #expect(areaMatch.fromUnit.id == "area.ft2")
        #expect(areaMatch.toUnit?.id == "area.m2")

        let cuMatch = try #require(UnitQueryParser.parse("1 cu. ft to cu. in"))
        #expect(cuMatch.category == .volume)
        #expect(cuMatch.fromUnit.id == "volume.ft3")
        #expect(cuMatch.toUnit?.id == "volume.in3")
        #expect(abs((cuMatch.convertedValue ?? .nan) - 1_728.0) < 1e-9)

        let flozMatch = try #require(UnitQueryParser.parse("8 fl. oz to ml"))
        #expect(flozMatch.category == .volume)
        #expect(flozMatch.fromUnit.id == "volume.floz")
        #expect(flozMatch.toUnit?.id == "volume.ml")

        let ukPintMatch = try #require(UnitQueryParser.parse("2 uk pints to l"))
        #expect(ukPintMatch.category == .volume)
        #expect(ukPintMatch.fromUnit.id == "volume.imp_pt")
        #expect(ukPintMatch.toUnit?.id == "volume.l")

        let ukGalMatch = try #require(UnitQueryParser.parse("1 uk gallon to uk pint"))
        #expect(ukGalMatch.category == .volume)
        #expect(ukGalMatch.fromUnit.id == "volume.imp_gal")
        #expect(ukGalMatch.toUnit?.id == "volume.imp_pt")
        #expect(abs((ukGalMatch.convertedValue ?? .nan) - 8.0) < 1e-9)
    }
}

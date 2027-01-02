//
//  UnitExhaustiveMatrixRoundTripTests.swift
//  UnitPinTests
//

import Foundation
import Testing
@testable import UnitPin

@Suite("Unit Converter Exhaustive Matrix & Round-Trip")
struct UnitExhaustiveMatrixRoundTripTests {

    // MARK: - Helpers

    private static func storageModes(for category: ConversionCategory) -> [DigitalStorageMode] {
        category == .digitalStorage ? DigitalStorageMode.allCases : [.siDecimal]
    }

    private static func unit(
        in category: ConversionCategory,
        id: String,
        mode: DigitalStorageMode = .siDecimal
    ) throws -> NamedDimension {
        try #require(
            category.crossStandardUnits(primaryMode: mode).first(where: { $0.id == id }),
            "Expected unit \(id) in category \(category.rawValue)"
        )
    }

    private static func makeIsolatedTempDirectory(tag: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("UnitPin-UnitMatrix-\(tag)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - 1. Full N×N Pairwise Conversion & Round-Trip Matrix (All 15 Categories)

    @Test("Identity and signed-zero normalization across all 15 categories and both storage modes")
    func identityAndZeroMatrix() {
        let service = UnitConversionService.shared
        let testValues: [Double] = [0.0, 1.0, -42.5, 1e9, 1e-9]
        var checkedUnits = 0

        for category in ConversionCategory.allCases {
            for mode in Self.storageModes(for: category) {
                let units = category.crossStandardUnits(primaryMode: mode)
                #expect(!units.isEmpty, "Category \(category.rawValue) (\(mode.rawValue)) must have units")

                for unit in units {
                    checkedUnits += 1
                    for value in testValues {
                        let result = service.convert(value: value, from: unit, to: unit)
                        #expect(
                            result == value,
                            "Identity mismatch for \(category.rawValue)::\(unit.id) with \(value): got \(result)"
                        )
                    }

                    let negZero = service.convert(value: -0.0, from: unit, to: unit)
                    #expect(negZero == 0.0, "Negative zero must convert to zero for \(unit.id)")
                    #expect(negZero.sign == .plus, "Negative zero must normalize to +0.0 for \(unit.id)")
                }
            }
        }

        // 15 categories total, with digitalStorage tested in both SI-primary and IEC-primary modes (12 units each).
        #expect(checkedUnits >= 139)
    }

    @Test("Full N×N pairwise forward and round-trip conversion matrix across all 15 categories")
    func fullPairwiseRoundTripMatrix() {
        let service = UnitConversionService.shared
        let magnitudes: [Double] = [0.0, 1.0, 123.456789, -42.5, 1e-6, 1e6]
        var totalOrderedPairs = 0
        var totalRoundTrips = 0

        for category in ConversionCategory.allCases {
            let bases: [Double] = (category == .typography) ? [12.0, 16.0, 24.0] : [16.0]

            for mode in Self.storageModes(for: category) {
                let units = category.crossStandardUnits(primaryMode: mode)

                for fromUnit in units {
                    for toUnit in units {
                        totalOrderedPairs += 1

                        for basePx in bases {
                            for value in magnitudes {
                                totalRoundTrips += 1
                                let forward = service.convert(
                                    value: value,
                                    from: fromUnit,
                                    to: toUnit,
                                    typographyBasePx: basePx
                                )
                                #expect(
                                    forward.isFinite,
                                    "Non-finite forward conversion \(value) \(fromUnit.id) -> \(toUnit.id) (basePx=\(basePx))"
                                )

                                let back = service.convert(
                                    value: forward,
                                    from: toUnit,
                                    to: fromUnit,
                                    typographyBasePx: basePx
                                )
                                #expect(
                                    back.isFinite,
                                    "Non-finite round-trip conversion \(value) \(fromUnit.id) -> \(toUnit.id) -> \(fromUnit.id)"
                                )

                                let tolerance = max(1e-9, abs(value) * 1e-9)
                                #expect(
                                    abs(back - value) <= tolerance,
                                    "Round-trip drift for \(value) \(fromUnit.id) -> \(toUnit.id) (basePx=\(basePx)): back=\(back), diff=\(abs(back - value))"
                                )
                            }
                        }
                    }
                }
            }
        }

        #expect(ConversionCategory.allCases.count == 15)
        #expect(totalOrderedPairs > 1_200)
        #expect(totalRoundTrips > 7_500)
    }

    @Test("3-hop transitivity matrix across all 15 categories including SI <-> IEC storage triples")
    func threeHopTransitivityMatrix() throws {
        let service = UnitConversionService.shared
        let sampleValues: [Double] = [0.0, 1.0, 42.5, -17.25, 1_000.0]
        var totalTriplesChecked = 0

        for category in ConversionCategory.allCases {
            let bases: [Double] = (category == .typography) ? [12.0, 16.0, 24.0] : [16.0]

            for mode in Self.storageModes(for: category) {
                let units = category.crossStandardUnits(primaryMode: mode)
                let first = units[0]
                let middle = units[units.count / 2]
                let last = units[units.count - 1]

                let triples: [(NamedDimension, NamedDimension, NamedDimension)] = [
                    (first, middle, last),
                    (last, middle, first),
                    (middle, first, last),
                    (first, last, middle)
                ]

                for (a, b, c) in triples {
                    for basePx in bases {
                        for value in sampleValues {
                            totalTriplesChecked += 1
                            let direct = service.convert(value: value, from: a, to: c, typographyBasePx: basePx)
                            let hop1 = service.convert(value: value, from: a, to: b, typographyBasePx: basePx)
                            let twoHop = service.convert(value: hop1, from: b, to: c, typographyBasePx: basePx)

                            #expect(direct.isFinite && hop1.isFinite && twoHop.isFinite)
                            let tolerance = max(1e-9, abs(direct) * 1e-9)
                            #expect(
                                abs(twoHop - direct) <= tolerance,
                                "Transitivity mismatch \(value) \(a.id) -> \(b.id) -> \(c.id): twoHop=\(twoHop), direct=\(direct)"
                            )
                        }
                    }
                }
            }
        }

        // Explicit cross-standard SI <-> IEC triples for Digital Storage
        let storageTriples: [(String, String, String)] = [
            ("storage.gb_si", "storage.gib_iec", "storage.kb_si"),
            ("storage.kib_iec", "storage.mb_si", "storage.pib_iec"),
            ("storage.b", "storage.tib_iec", "storage.tb_si"),
            ("storage.pb_si", "storage.mib_iec", "storage.B")
        ]
        for (aID, bID, cID) in storageTriples {
            let a = try Self.unit(in: .digitalStorage, id: aID, mode: .siDecimal)
            let b = try Self.unit(in: .digitalStorage, id: bID, mode: .siDecimal)
            let c = try Self.unit(in: .digitalStorage, id: cID, mode: .siDecimal)

            for value in sampleValues {
                totalTriplesChecked += 1
                let direct = service.convert(value: value, from: a, to: c)
                let hop1 = service.convert(value: value, from: a, to: b)
                let twoHop = service.convert(value: hop1, from: b, to: c)
                let tolerance = max(1e-9, abs(direct) * 1e-9)
                #expect(
                    abs(twoHop - direct) <= tolerance,
                    "SI/IEC transitivity mismatch \(value) \(aID) -> \(bID) -> \(cID): twoHop=\(twoHop), direct=\(direct)"
                )
            }
        }

        #expect(totalTriplesChecked >= 360)
    }

    @Test("Extreme magnitude overflow/underflow and non-finite propagation matrix")
    func extremeMagnitudeAndNonFiniteMatrix() throws {
        let service = UnitConversionService.shared

        let extremePairs: [(ConversionCategory, String, String)] = [
            (.length, "length.nm", "length.km"),
            (.digitalStorage, "storage.pb_si", "storage.b"),
            (.weight, "weight.ug", "weight.t"),
            (.time, "time.ns", "time.yr"),
            (.energy, "energy.ev", "energy.mj")
        ]
        let extremeMagnitudes: [Double] = [1e250, 1e-250, 1e300, 1e-305]

        for (category, firstID, secondID) in extremePairs {
            let first = try Self.unit(in: category, id: firstID)
            let second = try Self.unit(in: category, id: secondID)

            for (fromUnit, toUnit) in [(first, second), (second, first)] {
                let ratio = fromUnit.baseValue / toUnit.baseValue
                #expect(ratio.isFinite && ratio > 0.0)

                for magnitude in extremeMagnitudes {
                    let converted = service.convert(value: magnitude, from: fromUnit, to: toUnit)
                    // Log10 bounds check for IEEE 754 Double finite range (~1e-323 to ~1.79769e308)
                    let expectedLog10 = log10(magnitude) + log10(ratio)

                    if expectedLog10 < 308.0 && expectedLog10 > -307.0 {
                        #expect(
                            converted.isFinite && converted > 0.0,
                            "Expected finite positive result for \(magnitude) \(fromUnit.id) -> \(toUnit.id) (log10≈\(expectedLog10)), got \(converted)"
                        )
                        let expected = magnitude * ratio
                        if expected.isFinite && expected > 0.0 {
                            let relativeError = abs(converted - expected) / expected
                            #expect(
                                relativeError <= 1e-12,
                                "Precision loss for \(magnitude) \(fromUnit.id) -> \(toUnit.id): got \(converted), expected \(expected)"
                            )
                        }
                    } else if expectedLog10 > 308.5 {
                        #expect(
                            converted.isInfinite && converted.sign == .plus,
                            "Expected +infinity overflow for \(magnitude) \(fromUnit.id) -> \(toUnit.id), got \(converted)"
                        )
                    } else if expectedLog10 < -324.0 {
                        #expect(
                            converted == 0.0 && converted.sign == .plus,
                            "Expected +0.0 underflow for \(magnitude) \(fromUnit.id) -> \(toUnit.id), got \(converted)"
                        )
                    } else {
                        // Subnormal boundary band: must be finite and non-negative without crashing
                        #expect(converted.isFinite && converted >= 0.0)
                    }
                }

                // Non-finite propagation must never crash or fabricate finite values
                #expect(service.convert(value: .nan, from: fromUnit, to: toUnit).isNaN)
                let posInf = service.convert(value: .infinity, from: fromUnit, to: toUnit)
                #expect(posInf.isInfinite && posInf.sign == .plus)
                let negInf = service.convert(value: -.infinity, from: fromUnit, to: toUnit)
                #expect(negInf.isInfinite && negInf.sign == .minus)

                // Identity non-finite propagation
                #expect(service.convert(value: .nan, from: fromUnit, to: fromUnit).isNaN)
                #expect(service.convert(value: .infinity, from: fromUnit, to: fromUnit) == .infinity)
                #expect(service.convert(value: -.infinity, from: fromUnit, to: fromUnit) == -.infinity)
            }
        }

        // Cross-scale incompatibility (temperature <-> linear) returns NaN
        let celsius = try Self.unit(in: .temperature, id: "temp.c")
        let meters = try Self.unit(in: .length, id: "length.m")
        #expect(service.convert(value: 100.0, from: celsius, to: meters).isNaN)
        #expect(service.convert(value: 100.0, from: meters, to: celsius).isNaN)
    }

    // MARK: - 2. Exhaustive Temperature & Absolute-Zero Boundary Matrix

    @Test("All 4×4 temperature scale pairs across physical reference points")
    func temperatureAllSixteenPairsReferenceMatrix() throws {
        let service = UnitConversionService.shared
        let c = try Self.unit(in: .temperature, id: "temp.c")
        let f = try Self.unit(in: .temperature, id: "temp.f")
        let k = try Self.unit(in: .temperature, id: "temp.k")
        let r = try Self.unit(in: .temperature, id: "temp.r")
        let scales = [c, f, k, r]

        struct ReferencePoint {
            let label: String
            let values: [Double] // [°C, °F, K, °R]
        }

        let referencePoints: [ReferencePoint] = [
            ReferencePoint(label: "Absolute zero", values: [-273.15, -459.67, 0.0, 0.0]),
            ReferencePoint(label: "Water freezing", values: [0.0, 32.0, 273.15, 491.67]),
            ReferencePoint(label: "Water boiling", values: [100.0, 212.0, 373.15, 671.67]),
            ReferencePoint(label: "C/F crossover", values: [-40.0, -40.0, 233.15, 419.67])
        ]

        var pairsChecked = 0
        for point in referencePoints {
            for i in 0..<scales.count {
                for j in 0..<scales.count {
                    pairsChecked += 1
                    let actual = service.convert(value: point.values[i], from: scales[i], to: scales[j])
                    let expected = point.values[j]
                    #expect(
                        abs(actual - expected) <= 1e-11,
                        "\(point.label): \(point.values[i]) \(scales[i].symbol) -> \(scales[j].symbol) expected \(expected), got \(actual)"
                    )
                    if expected == 0.0 {
                        #expect(actual.sign == .plus, "Zero result should be +0.0 for \(point.label) \(scales[i].symbol) -> \(scales[j].symbol)")
                    }
                }
            }
        }

        // 4 reference points × 16 ordered pairs = 64 conversions
        #expect(pairsChecked == 64)

        // Temperature non-finite propagation across all 16 pairs
        for fromUnit in scales {
            for toUnit in scales {
                #expect(service.convert(value: .nan, from: fromUnit, to: toUnit).isNaN)
                let posInf = service.convert(value: .infinity, from: fromUnit, to: toUnit)
                #expect(posInf.isInfinite && posInf.sign == .plus)
                let negInf = service.convert(value: -.infinity, from: fromUnit, to: toUnit)
                #expect(negInf.isInfinite && negInf.sign == .minus)
            }
        }
    }

    @Test("isBelowAbsoluteZero boundary matrix across all 4 temperature scales and non-temperature units")
    func absoluteZeroBoundaryMatrix() throws {
        let service = UnitConversionService.shared
        let tempThresholds: [(id: String, absoluteZero: Double)] = [
            ("temp.c", -273.15),
            ("temp.f", -459.67),
            ("temp.k", 0.0),
            ("temp.r", 0.0)
        ]

        for entry in tempThresholds {
            let unit = try Self.unit(in: .temperature, id: entry.id)

            #expect(
                service.isBelowAbsoluteZero(value: entry.absoluteZero, unit: unit) == false,
                "Exact absolute zero must NOT be below absolute zero for \(entry.id)"
            )
            #expect(
                service.isBelowAbsoluteZero(value: entry.absoluteZero + 1e-6, unit: unit) == false,
                "absoluteZero + 1e-6 must NOT be below absolute zero for \(entry.id)"
            )
            #expect(
                service.isBelowAbsoluteZero(value: entry.absoluteZero - 1e-4, unit: unit) == true,
                "absoluteZero - 1e-4 MUST be below absolute zero for \(entry.id)"
            )
            #expect(
                service.isBelowAbsoluteZero(value: .nan, unit: unit) == false,
                "NaN must NOT be below absolute zero for \(entry.id)"
            )
            #expect(
                service.isBelowAbsoluteZero(value: -.infinity, unit: unit) == true,
                "-infinity MUST be below absolute zero for \(entry.id)"
            )
            #expect(
                service.isBelowAbsoluteZero(value: .infinity, unit: unit) == false,
                "+infinity must NOT be below absolute zero for \(entry.id)"
            )
        }

        // Every non-temperature unit across the other 14 categories must return false even at -999999
        for category in ConversionCategory.allCases where category != .temperature {
            for unit in category.crossStandardUnits(primaryMode: .siDecimal) {
                #expect(
                    service.isBelowAbsoluteZero(value: -999_999.0, unit: unit) == false,
                    "Non-temperature unit \(unit.id) must never report below absolute zero"
                )
            }
        }
    }

    // MARK: - 3. Exhaustive Formula & Compound Readout Matrix

    @Test("All N×N formula pairs across all 15 categories plus incompatible cross-category guard")
    func exhaustiveFormulaPairsMatrix() throws {
        let formulaService = UnitFormulaAndCompoundService.shared
        var totalPairs = 0

        for category in ConversionCategory.allCases {
            let units = category.crossStandardUnits(primaryMode: .siDecimal)

            for fromUnit in units {
                for toUnit in units {
                    totalPairs += 1
                    let info = formulaService.formula(from: fromUnit, to: toUnit, typographyBasePx: 16.0)

                    #expect(!info.equivalence.isEmpty, "Empty equivalence for \(fromUnit.id) -> \(toUnit.id)")
                    #expect(!info.formula.isEmpty, "Empty formula for \(fromUnit.id) -> \(toUnit.id)")
                    #expect(info.formula != "Unavailable", "Unavailable formula for \(fromUnit.id) -> \(toUnit.id)")
                    #expect(info.formula != "Incompatible units", "Incompatible formula for \(fromUnit.id) -> \(toUnit.id)")

                    if fromUnit.id == toUnit.id {
                        #expect(
                            info.formula == "Same unit (1:1)",
                            "Same-unit formula mismatch for \(fromUnit.id): got '\(info.formula)'"
                        )
                    } else if !fromUnit.isTemperature {
                        #expect(
                            info.formula.hasPrefix("Multiply by ") || info.formula.hasPrefix("Divide by "),
                            "Unexpected linear formula for \(fromUnit.id) -> \(toUnit.id): '\(info.formula)'"
                        )
                    }
                }
            }
        }

        // Cross-category incompatible pair (temperature vs linear, both directions)
        let celsius = try Self.unit(in: .temperature, id: "temp.c")
        let meters = try Self.unit(in: .length, id: "length.m")
        #expect(formulaService.formula(from: celsius, to: meters).formula == "Incompatible units")
        #expect(formulaService.formula(from: meters, to: celsius).formula == "Incompatible units")

        #expect(totalPairs > 1_100)
    }

    @Test("Compound readout carry-over, boundary limits, and non-compound category guards")
    func compoundReadoutCarryOverAndBoundaryMatrix() throws {
        let service = UnitFormulaAndCompoundService.shared

        // 1. Length (ft + in)
        let feet = try Self.unit(in: .length, id: "length.ft")
        let meters = try Self.unit(in: .length, id: "length.m")

        #expect(service.compoundReadout(value: 1.9999, unit: feet, category: .length)?.formatted == "2 ft 0 in")
        #expect(service.compoundReadout(value: 5.9999, unit: feet, category: .length)?.formatted == "6 ft 0 in")
        #expect(service.compoundReadout(value: 1.0, unit: feet, category: .length)?.formatted == "1 ft 0 in")
        #expect(service.compoundReadout(value: 0.3048, unit: meters, category: .length)?.formatted == "1 ft 0 in")
        #expect(service.compoundReadout(value: 0.9999, unit: feet, category: .length) == nil)
        #expect(service.compoundReadout(value: 1_000_000.0, unit: feet, category: .length) == nil)
        #expect(service.compoundReadout(value: 2_500_000.0, unit: feet, category: .length) == nil)
        #expect(service.compoundReadout(value: 0.0, unit: feet, category: .length) == nil)
        #expect(service.compoundReadout(value: -5.5, unit: feet, category: .length) == nil)
        #expect(service.compoundReadout(value: .nan, unit: feet, category: .length) == nil)
        #expect(service.compoundReadout(value: .infinity, unit: feet, category: .length) == nil)
        #expect(service.compoundReadout(value: -.infinity, unit: feet, category: .length) == nil)

        // Sweep near-carry fractional foot values: never emit "12 in"
        for whole in [1.0, 2.0, 10.0, 99.0] {
            for delta in [1e-2, 1e-3, 1e-4, 1e-5, 1e-6] {
                let candidate = whole + 1.0 - delta
                let readout = try #require(service.compoundReadout(value: candidate, unit: feet, category: .length))
                #expect(!readout.formatted.contains(" 12 in"), "Invalid carry-over: '\(readout.formatted)' for \(candidate) ft")
            }
        }

        // 2. Weight (lb + oz)
        let pounds = try Self.unit(in: .weight, id: "weight.lb")
        let kilograms = try Self.unit(in: .weight, id: "weight.kg")

        #expect(service.compoundReadout(value: 1.9999, unit: pounds, category: .weight)?.formatted == "2 lb 0 oz")
        #expect(service.compoundReadout(value: 10.9999, unit: pounds, category: .weight)?.formatted == "11 lb 0 oz")
        #expect(service.compoundReadout(value: 1.0, unit: pounds, category: .weight)?.formatted == "1 lb 0 oz")
        #expect(service.compoundReadout(value: 0.45359237, unit: kilograms, category: .weight)?.formatted == "1 lb 0 oz")
        #expect(service.compoundReadout(value: 0.9999, unit: pounds, category: .weight) == nil)
        #expect(service.compoundReadout(value: 1_000_000.0, unit: pounds, category: .weight) == nil)
        #expect(service.compoundReadout(value: 0.0, unit: pounds, category: .weight) == nil)
        #expect(service.compoundReadout(value: -10.0, unit: pounds, category: .weight) == nil)
        #expect(service.compoundReadout(value: .nan, unit: pounds, category: .weight) == nil)
        #expect(service.compoundReadout(value: .infinity, unit: pounds, category: .weight) == nil)

        for whole in [1.0, 5.0, 50.0] {
            for delta in [1e-2, 1e-3, 1e-4, 1e-5] {
                let candidate = whole + 1.0 - delta
                let readout = try #require(service.compoundReadout(value: candidate, unit: pounds, category: .weight))
                #expect(!readout.formatted.contains(" 16 oz"), "Invalid carry-over: '\(readout.formatted)' for \(candidate) lb")
            }
        }

        // 3. Time (d h m s)
        let seconds = try Self.unit(in: .time, id: "time.s")

        #expect(service.compoundReadout(value: 59.999, unit: seconds, category: .time) == nil)
        #expect(service.compoundReadout(value: 60.0, unit: seconds, category: .time)?.formatted == "1m 0s")
        #expect(service.compoundReadout(value: 119.999, unit: seconds, category: .time)?.formatted == "2m 0s")
        #expect(service.compoundReadout(value: 3_599.999, unit: seconds, category: .time)?.formatted == "1h 0m 0s")
        #expect(service.compoundReadout(value: 86_399.999, unit: seconds, category: .time)?.formatted == "1d 0h 0m 0s")
        #expect(service.compoundReadout(value: 172_799.999, unit: seconds, category: .time)?.formatted == "2d 0h 0m 0s")
        #expect(service.compoundReadout(value: 3_155_695_200.0, unit: seconds, category: .time) == nil)
        #expect(service.compoundReadout(value: 0.0, unit: seconds, category: .time) == nil)
        #expect(service.compoundReadout(value: -120.0, unit: seconds, category: .time) == nil)
        #expect(service.compoundReadout(value: .nan, unit: seconds, category: .time) == nil)
        #expect(service.compoundReadout(value: .infinity, unit: seconds, category: .time) == nil)

        let timeBoundaryProbes: [Double] = [
            60.0, 119.995, 119.999, 3_599.995, 3_599.999,
            86_399.995, 86_399.999, 86_400.0, 90_059.999
        ]
        for probe in timeBoundaryProbes {
            let readout = try #require(service.compoundReadout(value: probe, unit: seconds, category: .time))
            let tokens = readout.formatted.split(separator: " ").map(String.init)
            #expect(!tokens.contains("60s"), "Invalid 60s token in '\(readout.formatted)' for \(probe)s")
            #expect(!tokens.contains("60m"), "Invalid 60m token in '\(readout.formatted)' for \(probe)s")
            #expect(!tokens.contains("24h"), "Invalid 24h token in '\(readout.formatted)' for \(probe)s")
        }

        // 4. All other 12 non-compound categories must always return nil
        let nonCompoundCategories = ConversionCategory.allCases.filter {
            $0 != .length && $0 != .weight && $0 != .time
        }
        #expect(nonCompoundCategories.count == 12)
        for category in nonCompoundCategories {
            for unit in category.crossStandardUnits(primaryMode: .siDecimal) {
                #expect(
                    service.compoundReadout(value: 123.45, unit: unit, category: category) == nil,
                    "Expected nil compound readout for non-compound category \(category.rawValue) unit \(unit.id)"
                )
            }
        }
    }

    // MARK: - 4. Expression Parser, Feet-and-Inches & Formatting Round-Trip Matrix

    @Test("Expression precedence, associativity, Unicode operators, classification, and error matrix")
    func expressionParserMatrix() throws {
        let validCases: [(input: String, expected: Double, isExpr: Bool)] = [
            // Plain numbers & signed numbers -> isExpression == false
            ("0", 0.0, false),
            ("42", 42.0, false),
            ("-42.5", -42.5, false),
            ("+3.14", 3.14, false),
            ("−12.25", -12.25, false),
            ("1,234,567.89", 1_234_567.89, false),
            ("1.5e-3", 0.0015, false),
            ("2E+4", 20_000.0, false),
            ("3e−2", 0.03, false),
            // Expressions -> isExpression == true
            ("(42)", 42.0, true),
            ("2 + 3 * 4", 14.0, true),
            ("(2 + 3) * 4", 20.0, true),
            ("10 - 3 - 2", 5.0, true),
            ("10 − 3 − 2", 5.0, true),
            ("24 / 6 / 2", 2.0, true),
            ("24 ÷ 6 ÷ 2", 2.0, true),
            ("3 × 4 ÷ 2 + 5 − 1", 10.0, true),
            ("2^3^2", 512.0, true), // right-associative power
            ("(2^3)^2", 64.0, true),
            ("-2^2", -4.0, true), // unary binds looser than power
            ("(-2)^2", 4.0, true),
            ("2^-3", 0.125, true),
            ("2^−3", 0.125, true),
            ("--5 + +-2", 3.0, true),
            ("1,234,567.89 + 0.11", 1_234_568.0, true),
            ("((1.5e-3 × 2E+4) + (3e−2 ÷ 0.01)) ^ 2", 1_089.0, true),
            ("-(10 + 5) * (2 - 6) / 3", 20.0, true)
        ]

        for testCase in validCases {
            let evaluated = try UnitExpressionParser.evaluate(testCase.input)
            let tolerance = max(1e-12, abs(testCase.expected) * 1e-12)
            #expect(
                abs(evaluated - testCase.expected) <= tolerance,
                "Expression '\(testCase.input)' expected \(testCase.expected), got \(evaluated)"
            )
            #expect(
                UnitExpressionParser.isExpression(testCase.input) == testCase.isExpr,
                "isExpression('\(testCase.input)') expected \(testCase.isExpr)"
            )
        }

        // Exact nesting & power depth limits succeed
        let maxParensExpr = String(repeating: "(", count: 32) + "7" + String(repeating: ")", count: 32)
        #expect(try UnitExpressionParser.evaluate(maxParensExpr) == 7.0)
        let maxPowerExpr = Array(repeating: "1", count: 65).joined(separator: "^")
        #expect(try UnitExpressionParser.evaluate(maxPowerExpr) == 1.0)

        // Feet-and-inches strings also classify as expressions
        #expect(UnitExpressionParser.isExpression("5' 11\"") == true)
        #expect(UnitExpressionParser.isExpression("5 ft 11 in") == true)

        // Error matrix
        #expect(throws: ExpressionParseError.emptyInput) {
            _ = try UnitExpressionParser.evaluate("")
        }
        #expect(throws: ExpressionParseError.emptyInput) {
            _ = try UnitExpressionParser.evaluate("   \t\n  ")
        }
        #expect(throws: ExpressionParseError.divisionByZero) {
            _ = try UnitExpressionParser.evaluate("1 / (2 - 2)")
        }
        #expect(throws: ExpressionParseError.divisionByZero) {
            _ = try UnitExpressionParser.evaluate("10 ÷ 0")
        }

        for unmatched in ["(1 + 2", "1 + 2)", "((1 + 2)", "(1 + 2))", ")1("] {
            #expect(throws: ExpressionParseError.unmatchedParenthesis) {
                _ = try UnitExpressionParser.evaluate(unmatched)
            }
        }

        let tooDeepParens = String(repeating: "(", count: 33) + "1" + String(repeating: ")", count: 33)
        #expect(throws: ExpressionParseError.nestingTooDeep) {
            _ = try UnitExpressionParser.evaluate(tooDeepParens)
        }

        let tooDeepPower = Array(repeating: "2", count: 66).joined(separator: "^")
        #expect(throws: ExpressionParseError.nestingTooDeep) {
            _ = try UnitExpressionParser.evaluate(tooDeepPower)
        }

        #expect(throws: ExpressionParseError.nonFiniteResult) {
            _ = try UnitExpressionParser.evaluate("1e308 * 10")
        }

        let syntaxErrors: [String] = [
            "()",
            "1 + ()",
            "1,23",
            "1234,567",
            "1.2,3",
            "1,,000",
            ",100",
            "100,",
            "1.2.3",
            "1e",
            "1e+",
            String(repeating: "1", count: UnitExpressionParser.maxInputLength + 1)
        ]
        for badInput in syntaxErrors {
            do {
                _ = try UnitExpressionParser.evaluate(badInput)
                Issue.record("Expected invalidSyntax error for '\(badInput.prefix(32))'")
            } catch let error as ExpressionParseError {
                if case .invalidSyntax = error {
                    // expected
                } else {
                    Issue.record("Expected .invalidSyntax for '\(badInput.prefix(32))', got \(error)")
                }
            }
        }
    }

    @Test("Feet & inches canonical quote round-trip matrix across ASCII and Unicode variants")
    func feetAndInchesCanonicalRoundTripMatrix() throws {
        let cases: [(input: String, expectedFeet: Double)] = [
            ("5' 11\"", 5.0 + 11.0 / 12.0),
            ("5'11", 5.0 + 11.0 / 12.0),
            ("5 ft 11 in", 5.0 + 11.0 / 12.0),
            ("6 feet 2.5 inches", 6.0 + 2.5 / 12.0),
            ("5'\u{00A0}11\"", 5.0 + 11.0 / 12.0),
            ("1,234' 6.25''", 1_234.0 + 6.25 / 12.0),
            ("5\u{2019} 11\u{201D}", 5.0 + 11.0 / 12.0),
            ("5\u{2018} 11\u{201C}", 5.0 + 11.0 / 12.0),
            ("5\u{2032} 11\u{2033}", 5.0 + 11.0 / 12.0),
            ("0' 0\"", 0.0),
            ("12 foot 0.125 inch", 12.0 + 0.125 / 12.0)
        ]

        for entry in cases {
            let parsed = try #require(
                UnitExpressionParser.parseFeetAndInches(entry.input),
                "Failed to parse feet & inches input '\(entry.input)'"
            )
            #expect(
                abs(parsed - entry.expectedFeet) <= 1e-12,
                "Parsed feet mismatch for '\(entry.input)': got \(parsed), expected \(entry.expectedFeet)"
            )

            let canonical = try #require(
                UnitExpressionParser.canonicalFeetAndInchesQuoteString(entry.input),
                "Failed to produce canonical quote string for '\(entry.input)'"
            )
            #expect(canonical.contains("'") && canonical.hasSuffix("\""))

            let reparsed = try #require(
                UnitExpressionParser.parseFeetAndInches(canonical),
                "Failed to re-parse canonical string '\(canonical)'"
            )
            #expect(
                abs(reparsed - parsed) <= 1e-12,
                "Canonical round-trip drift for '\(entry.input)' -> '\(canonical)': \(reparsed) vs \(parsed)"
            )
        }
    }

    @Test("Format -> parse numeric round-trip matrix across precisions 0...15 and wide magnitudes")
    func formatToParseNumericRoundTripMatrix() throws {
        let service = UnitConversionService.shared
        let magnitudes: [Double] = [0.0, 1.0, -1.0, 0.001, -0.001, 1e-6, 1e-7, 1_234_567.89, 1e-10, 1e15, -459.67]

        for precision in 0...15 {
            let step = pow(10.0, -Double(precision))

            for value in magnitudes {
                let formatted = service.formatValue(value, decimalPrecision: precision)
                #expect(!formatted.isEmpty, "Empty formatted output for \(value) at precision \(precision)")

                let parsed = try #require(
                    UnitExpressionParser.parseValue(formatted),
                    "UnitExpressionParser failed to parse formatted '\(formatted)' (from \(value), p=\(precision))"
                )
                #expect(parsed.isFinite)

                let usesScientific = abs(value) >= 1e12 || (abs(value) > 0.0 && abs(value) < 1e-6)
                if usesScientific {
                    let relativeTolerance = 0.51 * step + 1e-12
                    let relativeError = abs(parsed - value) / max(abs(value), Double.leastNormalMagnitude)
                    #expect(
                        relativeError <= relativeTolerance,
                        "Scientific round-trip drift for \(value) (p=\(precision), '\(formatted)' -> \(parsed)): relErr=\(relativeError)"
                    )
                } else {
                    let absoluteTolerance = 0.51 * step + abs(value) * 1e-12 + 1e-12
                    #expect(
                        abs(parsed - value) <= absoluteTolerance,
                        "Decimal round-trip drift for \(value) (p=\(precision), '\(formatted)' -> \(parsed)): diff=\(abs(parsed - value))"
                    )
                }
            }
        }
    }

    // MARK: - 5. Exhaustive Unit Catalog Query & Search Matrix (115+ Units)

    @Test("Full unit catalog reachability by name & symbol plus zero duplicate IDs per category")
    func fullCatalogReachabilityAndUniquenessMatrix() {
        let parser = UnitQueryParser.shared
        var totalDistinctUnits = 0

        for category in ConversionCategory.allCases {
            for mode in Self.storageModes(for: category) {
                let units = category.crossStandardUnits(primaryMode: mode)
                let ids = units.map(\.id)
                #expect(
                    Set(ids).count == ids.count,
                    "Duplicate unit IDs found in \(category.rawValue) (\(mode.rawValue))"
                )

                for unit in units {
                    if category != .digitalStorage || mode == .siDecimal {
                        totalDistinctUnits += 1
                    }

                    let byName = parser.searchUnits(matching: unit.name, preferredStorageMode: mode, limit: 50)
                    #expect(
                        byName.contains { $0.category == category && $0.unit.id == unit.id },
                        "Unit \(category.rawValue)::\(unit.id) not discoverable by name '\(unit.name)' (mode=\(mode.rawValue))"
                    )

                    let bySymbol = parser.searchUnits(matching: unit.symbol, preferredStorageMode: mode, limit: 50)
                    #expect(
                        bySymbol.contains { $0.category == category && $0.unit.id == unit.id },
                        "Unit \(category.rawValue)::\(unit.id) not discoverable by symbol '\(unit.symbol)' (mode=\(mode.rawValue))"
                    )
                }
            }
        }

        // Verify catalog has 115+ distinct units (127 across 15 categories including SI & IEC storage)
        #expect(totalDistinctUnits >= 115)
    }

    @Test("All 8 connectors, expression LHS, feet-inches LHS, cross-standard storage, and Unicode normalization matrix")
    func connectorAndUnicodeNormalizationMatrix() throws {
        let parser = UnitQueryParser.shared
        let conversionService = UnitConversionService.shared
        let connectors = [" to ", " in ", " into ", " as ", " -> ", " => ", " → ", " = "]

        struct ConnectorScenario {
            let lhsValue: String
            let fromToken: String
            let toToken: String
            let expectedCategory: ConversionCategory
            let expectedFromID: String
            let expectedToID: String
            let expectedNumericInput: Double
        }

        let scenarios: [ConnectorScenario] = [
            ConnectorScenario(lhsValue: "10", fromToken: "km", toToken: "mi", expectedCategory: .length, expectedFromID: "length.km", expectedToID: "length.mi", expectedNumericInput: 10.0),
            ConnectorScenario(lhsValue: "(10 + 5)", fromToken: "km", toToken: "mi", expectedCategory: .length, expectedFromID: "length.km", expectedToID: "length.mi", expectedNumericInput: 15.0),
            ConnectorScenario(lhsValue: "2", fromToken: "GiB", toToken: "GB", expectedCategory: .digitalStorage, expectedFromID: "storage.gib_iec", expectedToID: "storage.gb_si", expectedNumericInput: 2.0),
            ConnectorScenario(lhsValue: "100", fromToken: "Mbps", toToken: "MB/s", expectedCategory: .dataTransfer, expectedFromID: "rate.mbps", expectedToID: "rate.MBps", expectedNumericInput: 100.0),
            ConnectorScenario(lhsValue: "25", fromToken: "℃", toToken: "℉", expectedCategory: .temperature, expectedFromID: "temp.c", expectedToID: "temp.f", expectedNumericInput: 25.0),
            ConnectorScenario(lhsValue: "500", fromToken: "μm", toToken: "mm", expectedCategory: .length, expectedFromID: "length.um", expectedToID: "length.mm", expectedNumericInput: 500.0),
            ConnectorScenario(lhsValue: "60", fromToken: "′", toToken: "°", expectedCategory: .angle, expectedFromID: "angle.arcmin", expectedToID: "angle.deg", expectedNumericInput: 60.0),
            ConnectorScenario(lhsValue: "3", fromToken: "kWh", toToken: "MJ", expectedCategory: .energy, expectedFromID: "energy.kwh", expectedToID: "energy.mj", expectedNumericInput: 3.0),
            ConnectorScenario(lhsValue: "2.5", fromToken: "rem", toToken: "px", expectedCategory: .typography, expectedFromID: "typo.rem", expectedToID: "typo.px", expectedNumericInput: 2.5)
        ]

        for scenario in scenarios {
            let fromUnit = try Self.unit(in: scenario.expectedCategory, id: scenario.expectedFromID)
            let toUnit = try Self.unit(in: scenario.expectedCategory, id: scenario.expectedToID)
            let expectedConverted = conversionService.convert(
                value: scenario.expectedNumericInput,
                from: fromUnit,
                to: toUnit,
                typographyBasePx: 16.0
            )

            for connector in connectors {
                let query = "\(scenario.lhsValue) \(scenario.fromToken)\(connector)\(scenario.toToken)"
                let match = try #require(
                    parser.parse(query, preferredStorageMode: .siDecimal, typographyBasePx: 16.0),
                    "Failed to parse query '\(query)'"
                )
                #expect(match.category == scenario.expectedCategory, "Category mismatch for '\(query)'")
                #expect(match.fromUnit.id == scenario.expectedFromID, "From unit mismatch for '\(query)'")
                #expect(match.toUnit?.id == scenario.expectedToID, "To unit mismatch for '\(query)'")

                let converted = try #require(match.convertedValue, "Missing convertedValue for '\(query)'")
                let tolerance = max(1e-9, abs(expectedConverted) * 1e-9)
                #expect(
                    abs(converted - expectedConverted) <= tolerance,
                    "Converted mismatch for '\(query)': got \(converted), expected \(expectedConverted)"
                )
            }
        }

        // Feet-and-inches LHS across all 8 connectors (e.g. "5' 11\" to cm")
        let feet = try Self.unit(in: .length, id: "length.ft")
        let cm = try Self.unit(in: .length, id: "length.cm")
        let expectedCm = conversionService.convert(value: 5.0 + 11.0 / 12.0, from: feet, to: cm)

        for connector in connectors {
            let query = "5' 11\"\(connector)cm"
            let match = try #require(parser.parse(query), "Failed to parse feet-inches query '\(query)'")
            #expect(match.category == .length)
            #expect(match.fromUnit.id == "length.ft")
            #expect(match.toUnit?.id == "length.cm")
            let converted = try #require(match.convertedValue)
            #expect(abs(converted - expectedCm) <= 1e-9, "Feet-inches converted mismatch for '\(query)'")
        }

        // Attached expression & Unicode variants (without space between number and symbol)
        let attachedQueries: [(query: String, fromID: String, toID: String, expected: Double)] = [
            ("(10 + 5) km -> mi", "length.km", "length.mi", 15_000.0 / 1_609.344),
            ("25℃ to ℉", "temp.c", "temp.f", 77.0),
            ("500 μm to mm", "length.um", "length.mm", 0.5),
            ("60′ to °", "angle.arcmin", "angle.deg", 1.0)
        ]
        for item in attachedQueries {
            let match = try #require(parser.parse(item.query), "Failed to parse '\(item.query)'")
            #expect(match.fromUnit.id == item.fromID)
            #expect(match.toUnit?.id == item.toID)
            let converted = try #require(match.convertedValue)
            #expect(abs(converted - item.expected) <= 1e-9)
        }
    }

    @Test("Case-sensitive conflict guard matrix for bit/byte and milli/mega symbols")
    func caseSensitiveConflictGuardMatrix() throws {
        let parser = UnitQueryParser.shared

        // Bit vs Byte: Mb vs MB, Mbps vs MB/s, b vs B
        let mbToKb = try #require(parser.parse("10 MB to KB"))
        #expect(mbToKb.fromUnit.id == "storage.mb_si")
        #expect(mbToKb.toUnit?.id == "storage.kb_si")
        #expect(abs((mbToKb.convertedValue ?? .nan) - 10_000.0) <= 1e-9)
        #expect(parser.parse("10 Mb to KB") == nil, "Mixed-case 'Mb' must not misresolve to Megabytes (MB)")
        #expect(parser.parse("10 Mb") == nil, "Single-sided 'Mb' must not misresolve to Megabytes (MB)")

        let mbpsToMBps = try #require(parser.parse("100 Mbps to MB/s"))
        #expect(mbpsToMBps.fromUnit.id == "rate.mbps")
        #expect(mbpsToMBps.toUnit?.id == "rate.MBps")
        #expect(abs((mbpsToMBps.convertedValue ?? .nan) - 12.5) <= 1e-9)

        let mBpsToMbps = try #require(parser.parse("100 MB/s to Mbps"))
        #expect(mBpsToMbps.fromUnit.id == "rate.MBps")
        #expect(mBpsToMbps.toUnit?.id == "rate.mbps")
        #expect(abs((mBpsToMbps.convertedValue ?? .nan) - 800.0) <= 1e-9)
        #expect(parser.parse("100 MB/s to Mb/s")?.convertedValue == 800.0)
        #expect(parser.parse("100 Mb/s to MB/s")?.convertedValue == 12.5)

        let bitsToBytes = try #require(parser.parse("8 b to B"))
        #expect(bitsToBytes.fromUnit.id == "storage.b")
        #expect(bitsToBytes.toUnit?.id == "storage.B")
        #expect(abs((bitsToBytes.convertedValue ?? .nan) - 1.0) <= 1e-9)

        let bytesToBits = try #require(parser.parse("8 B to b"))
        #expect(bytesToBits.fromUnit.id == "storage.B")
        #expect(bytesToBits.toUnit?.id == "storage.b")
        #expect(abs((bytesToBits.convertedValue ?? .nan) - 64.0) <= 1e-9)
        #expect(parser.parse("8 b")?.fromUnit.id == "storage.b")
        #expect(parser.parse("8 B")?.fromUnit.id == "storage.B")

        // Milli vs Mega: mW vs MW
        let milliwattsToWatts = try #require(parser.parse("1000 mW to W"))
        #expect(milliwattsToWatts.fromUnit.id == "power.mw_milli")
        #expect(abs((milliwattsToWatts.convertedValue ?? .nan) - 1.0) <= 1e-9)

        let megawattsToWatts = try #require(parser.parse("1 MW to W"))
        #expect(megawattsToWatts.fromUnit.id == "power.mw_mega")
        #expect(abs((megawattsToWatts.convertedValue ?? .nan) - 1_000_000.0) <= 1e-9)

        let megawattsToMilliwatts = try #require(parser.parse("1 MW to mW"))
        #expect(megawattsToMilliwatts.fromUnit.id == "power.mw_mega")
        #expect(megawattsToMilliwatts.toUnit?.id == "power.mw_milli")
        #expect(abs((megawattsToMilliwatts.convertedValue ?? .nan) - 1_000_000_000.0) <= 1e-6)

        // mHz vs MHz (millihertz not in catalog -> must NOT misresolve to MHz)
        let mhzToHz = try #require(parser.parse("1 MHz to Hz"))
        #expect(mhzToHz.fromUnit.id == "freq.mhz")
        #expect(abs((mhzToHz.convertedValue ?? .nan) - 1_000_000.0) <= 1e-9)
        #expect(parser.parse("1 mHz to Hz") == nil, "'mHz' must never misresolve to MHz")

        // mJ vs MJ (millijoule not in catalog -> must NOT misresolve to MJ)
        let mjToJ = try #require(parser.parse("1 MJ to J"))
        #expect(mjToJ.fromUnit.id == "energy.mj")
        #expect(abs((mjToJ.convertedValue ?? .nan) - 1_000_000.0) <= 1e-9)
        #expect(parser.parse("1 mJ to J") == nil, "'mJ' must never misresolve to MJ")

        // mL vs ML (megaliter not in catalog -> must NOT misresolve to mL)
        let mlToL = try #require(parser.parse("1000 mL to L"))
        #expect(mlToL.fromUnit.id == "volume.ml")
        #expect(abs((mlToL.convertedValue ?? .nan) - 1.0) <= 1e-9)
        #expect(parser.parse("1 ML to L") == nil, "'ML' must never misresolve to mL")

        // mPa vs MPa (millipascal not in catalog -> must NOT misresolve to MPa)
        let mpaToPa = try #require(parser.parse("1 MPa to Pa"))
        #expect(mpaToPa.fromUnit.id == "pressure.mpa")
        #expect(abs((mpaToPa.convertedValue ?? .nan) - 1_000_000.0) <= 1e-9)
        #expect(parser.parse("1 mPa to Pa") == nil, "'mPa' must never misresolve to MPa")
    }

    // MARK: - 6. Persistence & ViewModel State Round-Trip Matrix

    @Test("Isolated HistoryStorageService exact Equatable round-trip across all 15 categories")
    func persistenceExactRoundTripMatrix() throws {
        let tempDir = try Self.makeIsolatedTempDirectory(tag: "Persistence")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = HistoryStorageService(baseDirectoryURL: tempDir, legacyDefaults: nil)
        let conversionService = UnitConversionService.shared
        let baseDate = Date(timeIntervalSince1970: 1_750_000_000)

        // 1. ConversionRecord round-trip spanning all 15 categories + SI/IEC + expressions + feet-inches + Unicode
        var insertedRecords: [ConversionRecord] = []
        var offsetSeconds: TimeInterval = 0

        for category in ConversionCategory.allCases {
            for mode in Self.storageModes(for: category) {
                let units = category.crossStandardUnits(primaryMode: mode)
                let fromUnit = units[0]
                let toUnit = units[units.count - 1]
                let numericVal: Double = (category == .temperature) ? 25.0 : 12.5
                let rawFrom: String
                if category == .length {
                    rawFrom = "5' 11\""
                } else if category == .energy {
                    rawFrom = "(10 + 5) * 2"
                } else {
                    rawFrom = conversionService.formatValue(numericVal, decimalPrecision: 4)
                }

                let converted = conversionService.convert(value: numericVal, from: fromUnit, to: toUnit)
                let formattedTo = conversionService.formatValue(converted, decimalPrecision: 4)

                let record = ConversionRecord(
                    category: category.rawValue,
                    fromValue: rawFrom,
                    fromUnit: fromUnit.name,
                    toValue: formattedTo,
                    toUnit: toUnit.name,
                    timestamp: baseDate.addingTimeInterval(offsetSeconds),
                    fromUnitID: fromUnit.id,
                    toUnitID: toUnit.id,
                    storageModeRawValue: category == .digitalStorage ? mode.rawValue : nil
                )
                offsetSeconds += 10

                let appendResult = try storage.appendHistoryRecordThrowing(record)
                #expect(appendResult.didInsert == true, "Expected record insert for \(category.rawValue) (\(mode.rawValue))")
                insertedRecords.append(record)
            }
        }

        let reloadedHistory = try storage.loadHistoryThrowing()
        #expect(reloadedHistory.count == 16) // 15 categories + IEC storage mode
        #expect(reloadedHistory == Array(insertedRecords.reversed()))

        // 2. PinnedConversionPair round-trip across all 15 categories + SI/IEC
        var favorites: [PinnedConversionPair] = []
        for (idx, category) in ConversionCategory.allCases.enumerated() {
            for mode in Self.storageModes(for: category) {
                let units = category.crossStandardUnits(primaryMode: mode)
                let fromUnit = units[0]
                let toUnit = units[min(2, units.count - 1)]
                favorites.append(
                    PinnedConversionPair(
                        categoryRawValue: category.rawValue,
                        fromUnitID: fromUnit.id,
                        toUnitID: toUnit.id,
                        fromUnitName: fromUnit.name,
                        toUnitName: toUnit.name,
                        fromSymbol: fromUnit.symbol,
                        toSymbol: toUnit.symbol,
                        storageModeRawValue: mode.rawValue,
                        createdAt: baseDate.addingTimeInterval(TimeInterval(idx * 60))
                    )
                )
            }
        }
        try storage.saveFavoritesThrowing(favorites)
        let reloadedFavorites = try storage.loadFavoritesThrowing()
        #expect(reloadedFavorites.count == 16)
        #expect(reloadedFavorites == favorites)

        // 3. UnitConverterPreferences round-trip with per-category preferences for all 15 categories
        var categoryUnits: [String: CategoryUnitPreference] = [:]
        for category in ConversionCategory.allCases {
            let mode: DigitalStorageMode = (category == .digitalStorage) ? .binaryIEC : .siDecimal
            let units = category.crossStandardUnits(primaryMode: mode)
            categoryUnits[category.rawValue] = CategoryUnitPreference(
                fromUnitID: units[1].id,
                toUnitID: units[units.count - 1].id,
                storageModeRawValue: category == .digitalStorage ? mode.rawValue : nil
            )
        }
        let preferences = UnitConverterPreferences(
            lastSelectedCategoryRawValue: ConversionCategory.typography.rawValue,
            digitalStorageModeRawValue: DigitalStorageMode.binaryIEC.rawValue,
            decimalPrecision: 7,
            typographyBasePx: 20.0,
            categoryUnits: categoryUnits
        )
        try storage.savePreferencesThrowing(preferences)
        let reloadedPreferences = try storage.loadPreferencesThrowing()
        #expect(reloadedPreferences == preferences)
        #expect(reloadedPreferences.categoryUnits.count == 15)
    }

    @Test("UnitConverterViewModel multi-step workflow undo/redo round-trip and persistence reload")
    @MainActor
    func viewModelMultiStepUndoRedoAndPersistenceRoundTrip() throws {
        let tempDir = try Self.makeIsolatedTempDirectory(tag: "ViewModel")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = HistoryStorageService(baseDirectoryURL: tempDir, legacyDefaults: nil)
        let vm = UnitConverterViewModel(storage: storage, persistsChanges: true)

        var timeline: [UnitConverterSnapshot] = [vm.currentSnapshot()]

        // Step 1: Category switch -> Temperature
        vm.selectedCategory = .temperature
        #expect(vm.selectedCategory == .temperature)
        timeline.append(vm.currentSnapshot())

        // Step 2: Smart query -> Cross-standard Digital Storage (2 GiB to GB)
        #expect(vm.applySmartQuery("2 GiB to GB") == true)
        #expect(vm.selectedCategory == .digitalStorage)
        #expect(vm.digitalStorageMode == .binaryIEC)
        #expect(vm.fromUnit.id == "storage.gib_iec")
        #expect(vm.toUnit.id == "storage.gb_si")
        timeline.append(vm.currentSnapshot())

        // Step 3: Swap units (GB -> GiB)
        vm.swapUnits()
        #expect(vm.fromUnit.id == "storage.gb_si")
        #expect(vm.toUnit.id == "storage.gib_iec")
        timeline.append(vm.currentSnapshot())

        // Step 4: Precision change -> 5
        vm.decimalPrecision = 5
        #expect(vm.decimalPrecision == 5)
        timeline.append(vm.currentSnapshot())

        // Step 5: Pin current pair
        let pinned = try #require(vm.pinCurrentPair())
        #expect(vm.isCurrentPairPinned == true)
        #expect(pinned.categoryRawValue == ConversionCategory.digitalStorage.rawValue)
        #expect(pinned.fromUnitID == "storage.gb_si")
        #expect(pinned.toUnitID == "storage.gib_iec")

        // Step 6: Save current conversion to history
        let saveOutcome = vm.saveCurrentToHistoryOutcome()
        guard case .saved(let savedRecord) = saveOutcome else {
            Issue.record("Expected .saved outcome, got \(saveOutcome)")
            return
        }
        #expect(savedRecord.category == ConversionCategory.digitalStorage.rawValue)
        #expect(vm.history.first == savedRecord)

        // Step 7: Undo all the way back verifying every snapshot
        #expect(timeline.count == 5)
        for stepIndex in stride(from: timeline.count - 2, through: 0, by: -1) {
            #expect(vm.canUndo == true)
            vm.undo()
            #expect(
                vm.currentSnapshot() == timeline[stepIndex],
                "Undo to step \(stepIndex) failed to restore exact snapshot"
            )
        }
        #expect(vm.canUndo == false)

        // Step 8: Redo all the way forward verifying every snapshot
        for stepIndex in 1..<timeline.count {
            #expect(vm.canRedo == true)
            vm.redo()
            #expect(
                vm.currentSnapshot() == timeline[stepIndex],
                "Redo to step \(stepIndex) failed to restore exact snapshot"
            )
        }
        #expect(vm.canRedo == false)
        #expect(vm.currentSnapshot() == timeline.last)

        // Step 9: Reload persisted state in a brand-new ViewModel instance
        let reloadedVM = UnitConverterViewModel(storage: storage, persistsChanges: true)
        #expect(reloadedVM.selectedCategory == vm.selectedCategory)
        #expect(reloadedVM.digitalStorageMode == vm.digitalStorageMode)
        #expect(reloadedVM.fromUnit.id == vm.fromUnit.id)
        #expect(reloadedVM.toUnit.id == vm.toUnit.id)
        #expect(reloadedVM.decimalPrecision == vm.decimalPrecision)
        #expect(reloadedVM.typographyBasePx == vm.typographyBasePx)
        #expect(reloadedVM.pinnedPairs == vm.pinnedPairs)
        #expect(reloadedVM.isCurrentPairPinned == true)
        #expect(reloadedVM.history == vm.history)
    }
}

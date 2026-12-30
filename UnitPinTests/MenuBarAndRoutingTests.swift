//
//  MenuBarAndRoutingTests.swift
//  UnitPinTests
//

import XCTest
import SwiftUI
@testable import UnitPin

final class MenuBarAndRoutingTests: XCTestCase {

    // MARK: - Menu Bar Quick Convert Cross-Service Workflow

    func testQuickConvertParsesCommaGroupedAndWhitespaceInput() {
        let rawInput = " 1,250.5 "
        let cleaned = rawInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        let value = Double(cleaned)
        XCTAssertNotNil(value)
        XCTAssertTrue(value?.isFinite == true)

        let units = ConversionCategory.length.units()
        let meters = units[4] // Meters (m)
        let kilometers = units[5] // Kilometers (km)
        let result = UnitConversionService.shared.convert(value: value!, from: meters, to: kilometers)
        XCTAssertEqual(result, 1.2505, accuracy: 1e-9)
    }

    func testQuickConvertRejectsNonFiniteAndNonNumericInputs() {
        for raw in ["", "   ", "abc", "nan", "inf", "-infinity"] {
            let cleaned = raw
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: "")
            let parsed = Double(cleaned)
            let isValid = parsed.map(\.isFinite) ?? false
            XCTAssertFalse(isValid, "Expected \(raw.debugDescription) to be rejected")
        }
    }

    func testQuickConvertSubAbsoluteZeroDetectionAcrossTemperatureUnits() {
        let units = ConversionCategory.temperature.units()
        let celsius = units.first { $0.name.contains("Celsius") }!
        let fahrenheit = units.first { $0.name.contains("Fahrenheit") }!
        let kelvin = units.first { $0.name.contains("Kelvin") }!

        // Below absolute zero
        XCTAssertLessThan(UnitConversionService.shared.convert(value: -274.0, from: celsius, to: kelvin), -1e-9)
        XCTAssertLessThan(UnitConversionService.shared.convert(value: -460.0, from: fahrenheit, to: kelvin), -1e-9)
        XCTAssertLessThan(UnitConversionService.shared.convert(value: -0.5, from: kelvin, to: kelvin), -1e-9)

        // Exactly at absolute zero (must NOT trigger warning)
        XCTAssertGreaterThanOrEqual(UnitConversionService.shared.convert(value: -273.15, from: celsius, to: kelvin), -1e-9)
        XCTAssertGreaterThanOrEqual(UnitConversionService.shared.convert(value: 0.0, from: kelvin, to: kelvin), -1e-9)
    }
}

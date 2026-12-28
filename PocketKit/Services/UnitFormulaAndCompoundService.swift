//
//  UnitFormulaAndCompoundService.swift
//  PocketKit
//

import Foundation

nonisolated struct UnitFormulaInfo: Equatable, Sendable {
    let equivalence: String
    let formula: String

    nonisolated init(equivalence: String, formula: String) {
        self.equivalence = equivalence
        self.formula = formula
    }
}

nonisolated struct CompoundMeasurement: Equatable, Sendable {
    let label: String
    let formatted: String

    nonisolated init(label: String, formatted: String) {
        self.label = label
        self.formatted = formatted
    }
}

private nonisolated final class FactorFormatterCache: @unchecked Sendable {
    private let lock = NSLock()
    private let standardFormatter: NumberFormatter
    private let smallMagnitudeFormatter: NumberFormatter

    nonisolated init(locale: Locale) {
        let standard = NumberFormatter()
        standard.locale = locale
        standard.numberStyle = .decimal
        standard.decimalSeparator = "."
        standard.groupingSeparator = ","
        standard.groupingSize = 3
        standard.usesGroupingSeparator = true
        standard.minimumFractionDigits = 0
        standard.maximumFractionDigits = 6
        self.standardFormatter = standard

        let small = NumberFormatter()
        small.locale = locale
        small.numberStyle = .decimal
        small.decimalSeparator = "."
        small.groupingSeparator = ","
        small.groupingSize = 3
        small.usesGroupingSeparator = false
        small.usesSignificantDigits = true
        small.minimumSignificantDigits = 1
        small.maximumSignificantDigits = 6
        self.smallMagnitudeFormatter = small
    }

    nonisolated func format(_ value: Double, isLargeOrUnitMagnitude: Bool) -> String? {
        lock.lock()
        defer { lock.unlock() }
        let formatter = isLargeOrUnitMagnitude ? standardFormatter : smallMagnitudeFormatter
        return formatter.string(from: NSNumber(value: value))
    }
}

nonisolated struct UnitFormulaAndCompoundService: Sendable {
    nonisolated static let shared = UnitFormulaAndCompoundService()

    nonisolated private static let metersPerFoot: Double = 0.3048
    nonisolated private static let kilogramsPerPound: Double = 0.45359237
    nonisolated private static let maxImperialCompoundUnits: Double = 1_000_000.0
    nonisolated private static let minDurationSeconds: Double = 60.0
    nonisolated private static let maxDurationSeconds: Double = 3_155_695_200.0
    nonisolated private static let posixLocale = Locale(identifier: "en_US_POSIX")
    nonisolated private static let factorFormatters = FactorFormatterCache(locale: posixLocale)

    nonisolated init() {}

    // MARK: - Live Conversion Formulas

    nonisolated func formula(
        from: NamedDimension,
        to: NamedDimension,
        typographyBasePx: Double = 16.0
    ) -> UnitFormulaInfo {
        if from.id == to.id {
            return UnitFormulaInfo(
                equivalence: "1 \(from.symbol) = 1 \(to.symbol)",
                formula: "Same unit (1:1)"
            )
        }

        switch (from.scale, to.scale) {
        case (.temperature(let fromScale), .temperature(let toScale)):
            return temperatureFormula(from: fromScale, to: toScale, fromSymbol: from.symbol, toSymbol: to.symbol)

        case (.linear, .linear):
            let factor = UnitConversionService.shared.convert(
                value: 1.0,
                from: from,
                to: to,
                typographyBasePx: typographyBasePx
            )

            guard factor.isFinite, factor > 0.0 else {
                return UnitFormulaInfo(
                    equivalence: "1 \(from.symbol) = — \(to.symbol)",
                    formula: "Unavailable"
                )
            }

            let cleanFactor = formatFactor(factor)
            let equivalence = "1 \(from.symbol) = \(cleanFactor) \(to.symbol)"

            if factor >= 1.0 {
                return UnitFormulaInfo(
                    equivalence: equivalence,
                    formula: "Multiply by \(cleanFactor)"
                )
            }

            let inverse = UnitConversionService.shared.convert(
                value: 1.0,
                from: to,
                to: from,
                typographyBasePx: typographyBasePx
            )
            if inverse.isFinite, inverse > 0.0 {
                return UnitFormulaInfo(
                    equivalence: equivalence,
                    formula: "Divide by \(formatFactor(inverse))"
                )
            }

            return UnitFormulaInfo(
                equivalence: equivalence,
                formula: "Multiply by \(cleanFactor)"
            )

        case (.temperature, .linear), (.linear, .temperature):
            return UnitFormulaInfo(
                equivalence: "—",
                formula: "Incompatible units"
            )
        }
    }

    // MARK: - Compound Unit Readouts

    nonisolated func compoundReadout(
        value: Double,
        unit: NamedDimension,
        category: ConversionCategory
    ) -> CompoundMeasurement? {
        guard value.isFinite, value > 0.0 else {
            return nil
        }

        guard case .linear(let baseFactor) = unit.scale, baseFactor.isFinite, baseFactor > 0.0 else {
            return nil
        }

        switch category {
        case .length:
            return lengthCompoundReadout(value: value, metersPerUnit: baseFactor)

        case .weight:
            return weightCompoundReadout(value: value, kilogramsPerUnit: baseFactor)

        case .time:
            return timeCompoundReadout(value: value, secondsPerUnit: baseFactor)

        case .temperature,
             .digitalStorage,
             .area,
             .volume,
             .speed,
             .dataTransfer,
             .pressure,
             .energy,
             .power,
             .angle,
             .frequency,
             .typography:
            return nil
        }
    }

    // MARK: - Temperature Formulas

    nonisolated private func temperatureFormula(
        from: TemperatureScale,
        to: TemperatureScale,
        fromSymbol: String,
        toSymbol: String
    ) -> UnitFormulaInfo {
        switch (from, to) {
        case (.celsius, .fahrenheit):
            return UnitFormulaInfo(
                equivalence: "0 °C = 32 °F",
                formula: "°F = (°C × 9/5) + 32"
            )
        case (.fahrenheit, .celsius):
            return UnitFormulaInfo(
                equivalence: "32 °F = 0 °C",
                formula: "°C = (°F − 32) × 5/9"
            )
        case (.celsius, .kelvin):
            return UnitFormulaInfo(
                equivalence: "0 °C = 273.15 K",
                formula: "K = °C + 273.15"
            )
        case (.kelvin, .celsius):
            return UnitFormulaInfo(
                equivalence: "273.15 K = 0 °C",
                formula: "°C = K − 273.15"
            )
        case (.celsius, .rankine):
            return UnitFormulaInfo(
                equivalence: "0 °C = 491.67 °R",
                formula: "°R = (°C + 273.15) × 9/5"
            )
        case (.rankine, .celsius):
            return UnitFormulaInfo(
                equivalence: "491.67 °R = 0 °C",
                formula: "°C = (°R − 491.67) × 5/9"
            )
        case (.fahrenheit, .kelvin):
            return UnitFormulaInfo(
                equivalence: "32 °F = 273.15 K",
                formula: "K = (°F − 32) × 5/9 + 273.15"
            )
        case (.kelvin, .fahrenheit):
            return UnitFormulaInfo(
                equivalence: "273.15 K = 32 °F",
                formula: "°F = (K − 273.15) × 9/5 + 32"
            )
        case (.fahrenheit, .rankine):
            return UnitFormulaInfo(
                equivalence: "0 °F = 459.67 °R",
                formula: "°R = °F + 459.67"
            )
        case (.rankine, .fahrenheit):
            return UnitFormulaInfo(
                equivalence: "459.67 °R = 0 °F",
                formula: "°F = °R − 459.67"
            )
        case (.kelvin, .rankine):
            return UnitFormulaInfo(
                equivalence: "1 K = 1.8 °R",
                formula: "°R = K × 9/5"
            )
        case (.rankine, .kelvin):
            return UnitFormulaInfo(
                equivalence: "1.8 °R = 1 K",
                formula: "K = °R × 5/9"
            )
        case (.celsius, .celsius),
             (.fahrenheit, .fahrenheit),
             (.kelvin, .kelvin),
             (.rankine, .rankine):
            return UnitFormulaInfo(
                equivalence: "1 \(fromSymbol) = 1 \(toSymbol)",
                formula: "Same unit (1:1)"
            )
        }
    }

    // MARK: - Category Compound Helpers

    nonisolated private func lengthCompoundReadout(value: Double, metersPerUnit: Double) -> CompoundMeasurement? {
        let meters = UnitConversionService.shared.cleanFloatingPointNoise(value * metersPerUnit)
        guard meters.isFinite, meters > 0.0 else {
            return nil
        }

        let totalFeet = UnitConversionService.shared.cleanFloatingPointNoise(meters / Self.metersPerFoot)
        guard totalFeet.isFinite, totalFeet >= 1.0, totalFeet < Self.maxImperialCompoundUnits else {
            return nil
        }

        var wholeFeet = Int64(floor(totalFeet))
        let remainingFeet = totalFeet - Double(wholeFeet)
        var inches = (remainingFeet * 12.0 * 100.0).rounded() / 100.0

        if inches >= 12.0 {
            wholeFeet += 1
            inches = 0.0
        }

        return CompoundMeasurement(
            label: "Feet & Inches",
            formatted: "\(wholeFeet) ft \(formatCompoundDecimal(inches)) in"
        )
    }

    nonisolated private func weightCompoundReadout(value: Double, kilogramsPerUnit: Double) -> CompoundMeasurement? {
        let kilograms = UnitConversionService.shared.cleanFloatingPointNoise(value * kilogramsPerUnit)
        guard kilograms.isFinite, kilograms > 0.0 else {
            return nil
        }

        let totalPounds = UnitConversionService.shared.cleanFloatingPointNoise(kilograms / Self.kilogramsPerPound)
        guard totalPounds.isFinite, totalPounds >= 1.0, totalPounds < Self.maxImperialCompoundUnits else {
            return nil
        }

        var wholePounds = Int64(floor(totalPounds))
        let remainingPounds = totalPounds - Double(wholePounds)
        var ounces = (remainingPounds * 16.0 * 100.0).rounded() / 100.0

        if ounces >= 16.0 {
            wholePounds += 1
            ounces = 0.0
        }

        return CompoundMeasurement(
            label: "Pounds & Ounces",
            formatted: "\(wholePounds) lb \(formatCompoundDecimal(ounces)) oz"
        )
    }

    nonisolated private func timeCompoundReadout(value: Double, secondsPerUnit: Double) -> CompoundMeasurement? {
        let totalSeconds = UnitConversionService.shared.cleanFloatingPointNoise(value * secondsPerUnit)
        guard totalSeconds.isFinite,
              totalSeconds >= Self.minDurationSeconds,
              totalSeconds < Self.maxDurationSeconds else {
            return nil
        }

        let wholeTotal = Int64(floor(totalSeconds))
        let fractional = totalSeconds - Double(wholeTotal)

        var days = wholeTotal / 86_400
        var remainder = wholeTotal % 86_400
        var hours = remainder / 3_600
        remainder %= 3_600
        var minutes = remainder / 60
        let wholeSeconds = remainder % 60

        var seconds = ((Double(wholeSeconds) + fractional) * 100.0).rounded() / 100.0

        if seconds >= 60.0 {
            seconds = 0.0
            minutes += 1
        }
        if minutes >= 60 {
            minutes = 0
            hours += 1
        }
        if hours >= 24 {
            hours = 0
            days += 1
        }

        let formattedSeconds = formatCompoundDecimal(seconds)
        let formatted: String
        if days > 0 {
            formatted = "\(days)d \(hours)h \(minutes)m \(formattedSeconds)s"
        } else if hours > 0 {
            formatted = "\(hours)h \(minutes)m \(formattedSeconds)s"
        } else {
            formatted = "\(minutes)m \(formattedSeconds)s"
        }

        return CompoundMeasurement(
            label: "Duration",
            formatted: formatted
        )
    }

    // MARK: - Formatting Helpers

    nonisolated private func formatFactor(_ rawValue: Double) -> String {
        let value = UnitConversionService.shared.cleanFloatingPointNoise(rawValue)
        let magnitude = abs(value)

        if magnitude < 1e-6 || magnitude >= 1e12 {
            return formatScientific(value)
        }

        return Self.factorFormatters.format(value, isLargeOrUnitMagnitude: magnitude >= 1.0)
            ?? "\(value)"
    }

    nonisolated private func formatScientific(_ value: Double) -> String {
        let raw = String(format: "%.6g", locale: Self.posixLocale, value)
        guard let eIndex = raw.firstIndex(of: "e") ?? raw.firstIndex(of: "E") else {
            return raw
        }

        let mantissa = String(raw[..<eIndex])
        let exponentPart = String(raw[raw.index(after: eIndex)...])
        if let exponentInt = Int(exponentPart) {
            return "\(mantissa)e\(exponentInt)"
        }
        return raw
    }

    nonisolated private func formatCompoundDecimal(_ value: Double) -> String {
        let rounded = (value * 100.0).rounded() / 100.0
        if rounded == 0.0 {
            return "0"
        }
        if rounded == rounded.rounded(),
           rounded.isFinite,
           abs(rounded) < Double(Int64.max / 2) {
            return "\(Int64(rounded))"
        }

        var formatted = String(format: "%.2f", locale: Self.posixLocale, rounded)
        while formatted.hasSuffix("0") {
            formatted.removeLast()
        }
        if formatted.hasSuffix(".") {
            formatted.removeLast()
        }
        return formatted
    }
}

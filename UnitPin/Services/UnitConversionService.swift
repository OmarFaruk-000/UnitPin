//
//  UnitConversionService.swift
//  UnitPin
//
//  Created by Md. Omar Faruk on 12/9/26.
//

import Foundation

private nonisolated final class DecimalFormatterCache: @unchecked Sendable {
    private let lock = NSLock()
    private var formattersByPrecision: [Int: NumberFormatter] = [:]

    nonisolated init() {}

    nonisolated func format(_ value: Double, precision: Int, locale: Locale) -> String? {
        lock.lock()
        defer { lock.unlock() }

        let formatter: NumberFormatter
        if let cached = formattersByPrecision[precision] {
            formatter = cached
        } else {
            let created = NumberFormatter()
            created.locale = locale
            created.numberStyle = .decimal
            created.decimalSeparator = "."
            created.groupingSeparator = ","
            created.groupingSize = 3
            created.usesGroupingSeparator = true
            created.minimumFractionDigits = 0
            created.maximumFractionDigits = precision
            formattersByPrecision[precision] = created
            formatter = created
        }

        return formatter.string(from: NSNumber(value: value))
    }
}

nonisolated final class UnitConversionService: Sendable {
    nonisolated static let shared = UnitConversionService()
    nonisolated private static let cssPixelInMeters: Double = 0.0254 / 96.0
    nonisolated private static let relativeIntegerSnapTolerance: Double = 1e-12
    nonisolated private static let absoluteZeroToleranceKelvin: Double = -1e-9
    nonisolated private static let scientificLowerThreshold: Double = 1e-6
    nonisolated private static let scientificUpperThreshold: Double = 1e12
    nonisolated private static let posixLocale = Locale(identifier: "en_US_POSIX")
    nonisolated private let decimalFormatterCache = DecimalFormatterCache()

    nonisolated private init() {}

    nonisolated func convert(value: Double, from: NamedDimension, to: NamedDimension) -> Double {
        convert(value: value, from: from, to: to, typographyBasePx: 16.0)
    }

    nonisolated func convert(
        value: Double,
        from: NamedDimension,
        to: NamedDimension,
        typographyBasePx: Double
    ) -> Double {
        // Zero floating-point identity drift when converting a unit to itself.
        if from.id == to.id {
            guard value.isFinite else { return value }
            return value == 0.0 ? 0.0 : value
        }

        switch (from.scale, to.scale) {
        case (.temperature(let fromScale), .temperature(let toScale)):
            guard value.isFinite else { return value }
            let converted = convertTemperature(value: value, from: fromScale, to: toScale)
            return cleanFloatingPointNoise(converted)

        case (.linear(let fromFactor), .linear(let toFactor)):
            guard value.isFinite else { return value }
            let effectiveFrom = effectiveLinearFactor(
                for: from,
                baseFactor: fromFactor,
                typographyBasePx: typographyBasePx
            )
            let effectiveTo = effectiveLinearFactor(
                for: to,
                baseFactor: toFactor,
                typographyBasePx: typographyBasePx
            )
            guard effectiveFrom.isFinite, effectiveFrom > 0.0,
                  effectiveTo.isFinite, effectiveTo > 0.0 else {
                return .nan
            }
            if value == 0.0 {
                return 0.0
            }

            let product = value * effectiveFrom
            var converted = product / effectiveTo
            let intermediateUnderflowed = abs(product) < Double.leastNormalMagnitude
            if !converted.isFinite || converted == 0.0 || intermediateUnderflowed {
                var resolved = false
                let ratio = effectiveFrom / effectiveTo
                if ratio.isFinite, ratio > 0.0 {
                    let alt = value * ratio
                    if alt.isFinite, (alt != 0.0 || !converted.isFinite) {
                        converted = alt
                        resolved = (alt != 0.0)
                    }
                }
                if !resolved && (!converted.isFinite || converted == 0.0 || intermediateUnderflowed) {
                    let alt2 = (value / effectiveTo) * effectiveFrom
                    if alt2.isFinite, (alt2 != 0.0 || !converted.isFinite) {
                        converted = alt2
                    }
                }
            }
            return cleanFloatingPointNoise(converted)

        case (.temperature, .linear), (.linear, .temperature):
            return .nan
        }
    }

    nonisolated func cleanFloatingPointNoise(_ value: Double) -> Double {
        guard value.isFinite else { return value }

        if value == 0.0 {
            return 0.0
        }

        let rounded = value.rounded()
        if rounded != 0.0 {
            let tolerance = abs(rounded) * Self.relativeIntegerSnapTolerance
            if abs(value - rounded) <= tolerance {
                return rounded
            }
        }

        return value
    }

    nonisolated func formatValue(_ rawValue: Double, decimalPrecision: Int) -> String {
        if rawValue.isNaN || rawValue.isInfinite { return "" }

        let cleaned = cleanFloatingPointNoise(rawValue)
        let value = (cleaned == 0.0) ? 0.0 : cleaned
        if value == 0.0 {
            return "0"
        }

        let precision = UnitConverterPreferences.sanitizedDecimalPrecision(decimalPrecision)
        let magnitude = abs(value)

        if magnitude >= Self.scientificUpperThreshold || magnitude < Self.scientificLowerThreshold {
            return formatScientific(value, precision: precision)
        }

        // Preserve readable decimal strings for everyday small values (e.g. 1 mL -> 0.001 L)
        // that fall below the configured fixed decimal-place cutoff yet stay >= 1e-6.
        if magnitude < pow(10.0, -Double(precision)) {
            let significantDigits = max(precision, 1)
            return value.formatted(
                .number
                    .precision(.significantDigits(1...significantDigits))
                    .grouping(.never)
                    .locale(Self.posixLocale)
            )
        }

        return decimalFormatterCache.format(value, precision: precision, locale: Self.posixLocale)
            ?? String(format: "%.\(precision)f", locale: Self.posixLocale, value)
    }

    nonisolated private func formatScientific(_ value: Double, precision: Int) -> String {
        let raw = String(format: "%.\(precision)e", locale: Self.posixLocale, value).lowercased()
        guard precision > 2, let eIndex = raw.firstIndex(of: "e") else {
            return raw
        }

        var mantissa = String(raw[..<eIndex])
        let exponent = raw[raw.index(after: eIndex)...]
        if let dotIndex = mantissa.firstIndex(of: ".") {
            var fractionalDigits = mantissa.distance(from: mantissa.index(after: dotIndex), to: mantissa.endIndex)
            while fractionalDigits > 2 && mantissa.hasSuffix("0") {
                mantissa.removeLast()
                fractionalDigits -= 1
            }
        }
        return "\(mantissa)e\(exponent)"
    }

    nonisolated func isBelowAbsoluteZero(value: Double, unit: NamedDimension) -> Bool {
        guard case .temperature(let scale) = unit.scale else {
            return false
        }
        guard !value.isNaN else {
            return false
        }
        return toKelvin(value: value, scale: scale) < Self.absoluteZeroToleranceKelvin
    }

    nonisolated private func effectiveLinearFactor(
        for unit: NamedDimension,
        baseFactor: Double,
        typographyBasePx: Double
    ) -> Double {
        guard unit.id == "typo.rem" else {
            return baseFactor
        }
        // Preserve legacy fallback to 16 px for non-positive or non-finite inputs,
        // while clamping positive finite inputs to the canonical typography range.
        guard typographyBasePx.isFinite, typographyBasePx > 0.0 else {
            return 16.0 * Self.cssPixelInMeters
        }
        let safeBasePx = UnitConverterPreferences.sanitizedTypographyBasePx(typographyBasePx)
        return safeBasePx * Self.cssPixelInMeters
    }

    nonisolated private func convertTemperature(
        value: Double,
        from fromScale: TemperatureScale,
        to toScale: TemperatureScale
    ) -> Double {
        var kelvin = toKelvin(value: value, scale: fromScale)

        // Eliminate additive offset cancellation noise at absolute zero (e.g. -459.67 °F -> 0 K).
        if (fromScale == .celsius || fromScale == .fahrenheit), abs(kelvin) < 1e-12 {
            kelvin = 0.0
        }

        let result = fromKelvin(kelvin, to: toScale)

        // Eliminate additive offset cancellation noise at 0 °C / 0 °F (e.g. 491.67 °R -> 0 °C, 459.67 °R -> 0 °F).
        if (toScale == .celsius || toScale == .fahrenheit), abs(result) < 1e-12 {
            return 0.0
        }

        return result
    }

    nonisolated private func toKelvin(value: Double, scale: TemperatureScale) -> Double {
        switch scale {
        case .celsius:
            return value + 273.15
        case .fahrenheit:
            return (value - 32.0) * 5.0 / 9.0 + 273.15
        case .kelvin:
            return value
        case .rankine:
            return value * 5.0 / 9.0
        }
    }

    nonisolated private func fromKelvin(_ kelvin: Double, to scale: TemperatureScale) -> Double {
        switch scale {
        case .celsius:
            if kelvin == 0.0 {
                return -273.15
            }
            return kelvin - 273.15
        case .fahrenheit:
            if kelvin == 0.0 {
                return -459.67
            }
            return (kelvin - 273.15) * 9.0 / 5.0 + 32.0
        case .kelvin:
            return kelvin
        case .rankine:
            return kelvin * 9.0 / 5.0
        }
    }
}

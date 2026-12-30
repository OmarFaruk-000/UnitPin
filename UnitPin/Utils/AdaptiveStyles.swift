import SwiftUI

struct AdaptiveBorderColor: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        let isIncreasedContrast = environment.colorSchemeContrast == .increased
        if environment.colorScheme == .light {
            return Color.black.opacity(isIncreasedContrast ? 0.42 : 0.20)
        } else {
            return Color.white.opacity(isIncreasedContrast ? 0.36 : 0.20)
        }
    }
}

struct AdaptiveCardBackground: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .light ? Color(nsColor: .controlBackgroundColor) : Color.white.opacity(0.05)
    }
}

/// Outer workspace canvas background: cool light-gray window surface in Light Mode so
/// elevated white cards read with crisp depth; Dark Mode remains exact `.controlBackgroundColor`.
struct AdaptiveWorkspaceCanvas: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .light
            ? Color(nsColor: .windowBackgroundColor)
            : Color(nsColor: .controlBackgroundColor)
    }
}

/// High-legibility secondary label ink (~7.5:1 WCAG AAA on white in Light Mode across
/// every macOS display preset); Dark Mode stays exact `.secondary`.
struct AdaptiveSecondaryText: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        let isIncreasedContrast = environment.colorSchemeContrast == .increased
        if environment.colorScheme == .light {
            return Color(nsColor: .labelColor).opacity(isIncreasedContrast ? 0.88 : 0.76)
        } else {
            return .secondary
        }
    }
}

/// Display-preset-resilient muted metadata/placeholder ink (~5.2:1 WCAG AA+ on white in Light Mode);
/// Dark Mode preserves the caller's exact semantic hierarchy (`.tertiary` or `.secondary`).
struct AdaptiveMutedText: ShapeStyle {
    enum DarkStyle: Sendable {
        case secondary
        case tertiary
    }

    let darkStyle: DarkStyle

    init(darkStyle: DarkStyle = .tertiary) {
        self.darkStyle = darkStyle
    }

    func resolve(in environment: EnvironmentValues) -> Color {
        let isIncreasedContrast = environment.colorSchemeContrast == .increased
        if environment.colorScheme == .light {
            return Color(nsColor: .labelColor).opacity(isIncreasedContrast ? 0.74 : 0.62)
        } else {
            switch darkStyle {
            case .secondary:
                return .secondary
            case .tertiary:
                return Color(nsColor: .tertiaryLabelColor)
            }
        }
    }
}

/// Subtle neutral fill for chips, badges, and recessed controls inside white cards;
/// Dark Mode remains exact `Color.white.opacity(0.06)`.
struct AdaptiveSubtleFill: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        environment.colorScheme == .light
            ? Color.black.opacity(0.055)
            : Color.white.opacity(0.06)
    }
}

/// High-contrast semantic ink for status pills, WCAG badges, and banners in Light Mode
/// (passing WCAG AA+ across macOS Display Presets); Dark Mode preserves exact system tints.
struct AdaptiveSemanticInk: ShapeStyle {
    enum Tone: Sendable {
        case green
        case red
        case blue
        case orange
        case purple
        case neutral
    }

    let tone: Tone

    func resolve(in environment: EnvironmentValues) -> Color {
        let isIncreasedContrast = environment.colorSchemeContrast == .increased
        if environment.colorScheme == .light {
            switch tone {
            case .green:
                return isIncreasedContrast
                    ? Color(red: 0.04, green: 0.34, blue: 0.12)
                    : Color(red: 0.07, green: 0.43, blue: 0.17)
            case .red:
                return isIncreasedContrast
                    ? Color(red: 0.58, green: 0.06, blue: 0.06)
                    : Color(red: 0.70, green: 0.10, blue: 0.10)
            case .blue:
                return isIncreasedContrast
                    ? Color(red: 0.02, green: 0.27, blue: 0.60)
                    : Color(red: 0.04, green: 0.35, blue: 0.72)
            case .orange:
                return isIncreasedContrast
                    ? Color(red: 0.52, green: 0.25, blue: 0.00)
                    : Color(red: 0.64, green: 0.32, blue: 0.00)
            case .purple:
                return isIncreasedContrast
                    ? Color(red: 0.36, green: 0.10, blue: 0.58)
                    : Color(red: 0.45, green: 0.16, blue: 0.68)
            case .neutral:
                return Color(nsColor: .labelColor).opacity(isIncreasedContrast ? 0.88 : 0.76)
            }
        } else {
            switch tone {
            case .green: return .green
            case .red: return .red
            case .blue: return .blue
            case .orange: return .orange
            case .purple: return .purple
            case .neutral: return .secondary
            }
        }
    }
}

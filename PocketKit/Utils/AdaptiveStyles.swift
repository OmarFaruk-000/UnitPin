import SwiftUI

struct AdaptiveBorderColor: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color {
        let isIncreasedContrast = environment.colorSchemeContrast == .increased
        if environment.colorScheme == .light {
            return Color.black.opacity(isIncreasedContrast ? 0.45 : 0.28)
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

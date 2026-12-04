import SwiftUI

struct AppTypography {
    static let minimum = 80
    static let maximum = 150
    static let standard = 100
    static let step = 10

    let percent: Int

    init(percent: Int = Self.standard) {
        self.percent = min(Self.maximum, max(Self.minimum, percent))
    }

    func size(_ points: CGFloat) -> CGFloat {
        points * CGFloat(percent) / 100
    }

    func font(_ points: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: size(points), weight: weight, design: design)
    }

    var bodyFont: Font? {
        percent == Self.standard ? nil : font(.body)
    }

    func font(_ style: Font.TextStyle, weight: Font.Weight? = nil, design: Font.Design = .default) -> Font {
        if percent == Self.standard {
            return .system(style, design: design, weight: weight)
        }

        let textStyle: NSFont.TextStyle = switch style {
        case .title: .title1
        case .title3: .title3
        case .headline: .headline
        case .callout: .callout
        case .caption: .caption1
        default: .body
        }
        return font(NSFont.preferredFont(forTextStyle: textStyle, options: [:]).pointSize,
                    weight: weight ?? (style == .headline ? .semibold : .regular), design: design)
    }
}

private struct AppTypographyKey: EnvironmentKey {
    static let defaultValue = AppTypography()
}

extension EnvironmentValues {
    var appTypography: AppTypography {
        get { self[AppTypographyKey.self] }
        set { self[AppTypographyKey.self] = newValue }
    }
}

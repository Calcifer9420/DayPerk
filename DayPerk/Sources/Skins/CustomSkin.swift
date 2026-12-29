import AppKit
import SwiftUI

struct CustomSkin: BrewSkin {
    func palette(custom theme: BrewTheme) -> BrewPalette {
        BrewPalette(accent: theme.nsColor, canvas: theme.canvasNSColor,
            surface: theme.nsColor.blended(withFraction: 0.81, of: .black)!,
            sidebar: theme.nsColor.blended(withFraction: 0.76, of: .black)!, secondary: theme.nsColor, dark: true)
    }
    var isCustomizable: Bool { true }
    var isPlain: Bool { true }
    var chartTreatment: WorkStatusChartTreatment { .plain }

    func panelOutline(in rect: CGRect) -> Path {
        contourPath(in: rect, radius: 12)
    }

    var controlsOnArtwork: Bool { false }

    func fieldOpacity(_ palette: BrewPalette, focused: Bool) -> Double {
        1
    }

    var toggleArtwork: BrewToggleArtwork { .native }
    var toggleAnimationDuration: Double? { 0.16 }

    func backgroundTextureStrength(panel: Bool) -> Double? {
        nil
    }

    var buttonAccent: BrewButtonAccentKind { .none }

    func secondarySurfaceOpacity(_ palette: BrewPalette) -> Double {
        palette.isDark ? 0.40 : 0.34
    }

    var goalTrack: BrewGoalTrackKind { .none }

    var iconGripCap: CGLineCap { .round }

    var previewChromeTexture: Double? { nil }
}

import SwiftUI

struct BrewDateFieldSurface: View {
    var active = false
    var hovered = false

    var body: some View { BrewFieldSurface(focused: active, hovered: hovered) }
}

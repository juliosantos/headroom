import HeadroomCore
import SwiftUI

struct HeadroomRootView: View {
    @ObservedObject var model: HeadroomModel

    var body: some View {
        VStack(spacing: 0) {
            HeaderView(model: model)
                .frame(height: Metrics.headerHeight)
            Separator()
            Group {
                if model.showingSettings {
                    SettingsSheetView(model: model)
                } else {
                    MatrixView(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Separator()
            FooterView(model: model)
                .frame(height: Metrics.footerHeight)
        }
        .frame(width: Metrics.panelWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay {
            RoundedRectangle(cornerRadius: Metrics.cornerRadius)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        }
        .transaction { $0.animation = nil }
    }
}

struct Separator: View {
    var body: some View {
        Rectangle()
            .fill(.separator)
            .frame(height: Metrics.separatorHeight)
    }
}

extension View {
    /// `focusEffectDisabled` needs macOS 14. Ventura keeps its default focus ring.
    @ViewBuilder
    func hidesFocusEffect() -> some View {
        if #available(macOS 14, *) {
            focusEffectDisabled()
        } else {
            self
        }
    }
}

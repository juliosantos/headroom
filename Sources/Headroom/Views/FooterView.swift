import AppKit
import HeadroomCore
import SwiftUI

struct FooterView: View {
    @ObservedObject var model: HeadroomModel

    var body: some View {
        HStack(spacing: 4) {
            if let banner = model.copiedBanner {
                Label(banner, systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 8)
            }
            Spacer(minLength: 0)

            Button {
                model.showingSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.showingSettings ? Color.accentColor : Color.secondary)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(FooterButtonStyle())
            .help("Settings")
            .accessibilityLabel("Settings")

            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(FooterButtonStyle())
            .help("Quit Headroom")
            .accessibilityLabel("Quit Headroom")
        }
        .padding(.horizontal, 6)
    }
}

private struct FooterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FooterButtonBody(configuration: configuration)
    }
}

private struct FooterButtonBody: View {
    let configuration: ButtonStyle.Configuration
    @State private var hovering = false

    var body: some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(.quaternary)
                    .opacity(configuration.isPressed ? 1 : hovering ? 0.8 : 0)
            }
            .onHover { hovering = $0 }
            .hidesFocusEffect()
    }
}

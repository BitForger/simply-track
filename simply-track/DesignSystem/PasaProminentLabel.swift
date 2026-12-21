import SwiftUI

extension View {
    /// The label of a prominent button, readable on the accent fill in both appearances. The system's
    /// white is only 2.2:1 on the light forest of dark mode. Put it on the label, not the button.
    func pasaProminentLabel() -> some View {
        modifier(PasaProminentLabel())
    }
}

private struct PasaProminentLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        // A disabled button drops the accent fill, so it keeps the system's dimmed label.
        if isEnabled {
            content.foregroundStyle(Color.pasaOnAccent)
        } else {
            content
        }
    }
}

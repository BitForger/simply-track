import SwiftUI

extension View {
    func pasaProminentLabel() -> some View {
        modifier(PasaProminentLabel())
    }
}

private struct PasaProminentLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if isEnabled {
            content.foregroundStyle(Color.pasaOnAccent)
        } else {
            content
        }
    }
}

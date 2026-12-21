import SwiftUI

/// Buttons pinned under a setup step's form.
struct OnboardingButtonBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 10) {
            content
        }
        .controlSize(.large)
        .padding(.horizontal)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color.pasaBackground)
    }
}

struct OnboardingPrimaryButton: View {
    let title: String
    var isWorking = false
    let action: () -> Void

    var body: some View {
        if #available(iOS 26.0, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.borderedProminent)
        }
    }

    private var button: some View {
        Button(action: action) {
            Group {
                if isWorking {
                    ProgressView()
                        .accessibilityLabel(title)
                } else {
                    Text(title)
                        .pasaProminentLabel()
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// An icon, a title and a line under it.
struct OnboardingFeatureRow: View {
    let title: String
    let detail: String
    let systemImage: String
    let color: Color

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(color)
        }
        .pasaRowBackground()
    }
}

extension View {
    /// The trailing Skip or Cancel of a setup step.
    func onboardingExit(_ title: String, action: @escaping () -> Void) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(title, action: action)
            }
        }
    }
}

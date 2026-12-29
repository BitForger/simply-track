import SwiftUI
import SwiftData

/// Shown while iCloud brings the targets, foods and dishes back. It creates nothing.
struct RestoreWaitingView: View {
    /// True once the settings are here, false when the user goes on without waiting.
    let onFinish: (_ hasArrived: Bool) -> Void

    @Query private var settings: [SyncedSettings]
    @State private var isSlow = false
    @ScaledMetric(relativeTo: .largeTitle) private var markHeight: CGFloat = 88

    var body: some View {
        // Scrolls only when the largest text sizes don't fit, and stays centered otherwise.
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    PasaMark()
                        .frame(height: markHeight)
                    if !isSlow {
                        ProgressView()
                            .controlSize(.large)
                    }
                    Text(isSlow
                         ? "Still syncing. Your targets and dishes will appear as they arrive."
                         : "Bringing back your targets and dishes…")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if isSlow {
                        OnboardingPrimaryButton(title: "Continue", action: { onFinish(false) })
                            .controlSize(.large)
                    }
                }
                .padding(32)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.pasaBackground.ignoresSafeArea())
        .task {
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            isSlow = true
        }
        .onChange(of: settings.isEmpty, initial: true) { _, isEmpty in
            if !isEmpty { onFinish(true) }
        }
    }
}

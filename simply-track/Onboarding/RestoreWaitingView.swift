import SwiftUI
import SwiftData

/// Shown while iCloud brings the data back. It creates nothing: no profile and no Suggested foods.
struct RestoreWaitingView: View {
    let onFinish: () -> Void

    @Query private var profiles: [UserProfile]
    @Query private var entries: [FoodEntry]
    @State private var isSlow = false
    @ScaledMetric(relativeTo: .largeTitle) private var markHeight: CGFloat = 88

    private var hasArrived: Bool {
        OnboardingCompletion.restoreHasArrived(profiles: profiles, hasEntries: !entries.isEmpty)
    }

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
                         ? "Still syncing. Meals will appear as they arrive."
                         : "Bringing back your meals and targets…")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if isSlow {
                        OnboardingPrimaryButton(title: "Continue", action: onFinish)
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
        .onChange(of: hasArrived, initial: true) { _, arrived in
            if arrived { onFinish() }
        }
    }
}

import SwiftUI
import SwiftData

struct RestoreWaitingView: View {
    let onFinish: (_ hasArrived: Bool) throws -> Void

    @Query private var settings: [SyncedSettings]
    @State private var isSlow = false
    @State private var showingSaveError = false
    @ScaledMetric(relativeTo: .largeTitle) private var markHeight: CGFloat = 88

    var body: some View {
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
                        OnboardingPrimaryButton(title: "Continue", action: { finish(hasArrived: false) })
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
            if !isEmpty { finish(hasArrived: true) }
        }
        .setupSaveAlert(isPresented: $showingSaveError)
    }

    private func finish(hasArrived: Bool) {
        do {
            try onFinish(hasArrived)
        } catch {
            showingSaveError = true
        }
    }
}

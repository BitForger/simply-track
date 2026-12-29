import SwiftUI

/// Step 1: what Pasa does, or the offer to restore when iCloud already holds Pasa data.
struct WelcomeStepView: View {
    let model: OnboardingFlowModel
    let onStart: () -> Void
    let onRestore: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var markHeight: CGFloat = 88

    private var isChecking: Bool { model.mode == .firstRun && model.hasICloudData == nil }
    private var offersRestore: Bool { model.mode == .firstRun && model.hasICloudData == true }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 8) {
                    PasaMark()
                        .frame(height: markHeight)
                    Text("Welcome to Pasa")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("One number for today, and a quiet eye on the week.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }

            Section {
                if offersRestore {
                    OnboardingFeatureRow(
                        title: "Your Pasa data is in iCloud.",
                        detail: "Restore your dishes, foods and targets on this device. Meals come back from Apple Health.",
                        systemImage: "icloud",
                        color: .pasaWeekly
                    )
                } else {
                    OnboardingFeatureRow(
                        title: "A daily target that's yours",
                        detail: "Set from your body and goal, or your own number.",
                        systemImage: "target",
                        color: .pasaDaily
                    )
                    OnboardingFeatureRow(
                        title: "A calm week",
                        detail: "The week only speaks up if it's heading over.",
                        systemImage: "calendar",
                        color: .pasaDaily
                    )
                    OnboardingFeatureRow(
                        title: "Private by design",
                        detail: "Your meals stay on this device and, if you choose, in Apple Health. No accounts.",
                        systemImage: "lock.shield",
                        color: .pasaWeekly
                    )
                }
            }
        }
        .pasaListBackground()
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            OnboardingButtonBar {
                if offersRestore {
                    OnboardingPrimaryButton(title: "Restore from iCloud", action: onRestore)
                    Button(action: onStart) {
                        Text("Start Fresh").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                } else {
                    OnboardingPrimaryButton(title: "Get Started", isWorking: isChecking, action: onStart)
                        .disabled(isChecking)
                }
            }
        }
        .task {
            guard isChecking else { return }
            model.hasICloudData = await ICloudRestoreDetector.hasData()
        }
    }
}

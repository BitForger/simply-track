import SwiftUI

/// The four setup steps. First run starts at Welcome; Personalize Target starts at About You and ends
/// at Your Target. After a restore only About You and Optional are left to do.
struct OnboardingFlowView: View {
    private enum Step: Hashable {
        case aboutYou, target, permissions
    }

    @Bindable var model: OnboardingFlowModel
    let requestHealth: () async -> Bool
    let onReminderOn: () -> Void
    /// Returns false when iCloud sync couldn't be opened.
    let onRestore: () -> Bool
    let onFinish: () -> Void
    /// Skip on first run, Cancel otherwise.
    let onSkip: () -> Void

    @State private var path: [Step] = []
    @State private var showingSkipAlert = false
    @State private var showingRestoreError = false

    private var isFirstRun: Bool { model.mode == .firstRun }
    private var exitTitle: String { isFirstRun ? "Skip" : "Cancel" }
    private var showsStepNumbers: Bool { model.mode == .firstRun || model.mode == .rerun }

    var body: some View {
        NavigationStack(path: $path) {
            root
                .navigationDestination(for: Step.self) { step in
                    view(for: step)
                }
        }
        .alert("Skip Setup?", isPresented: $showingSkipAlert) {
            Button("Skip", action: onSkip)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Pasa will start with 2,000 a day. You can personalize it any time in Settings.")
        }
        .alert("Couldn't Open iCloud", isPresented: $showingRestoreError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your data is still in iCloud. Try again, or start fresh and turn on sync later in Settings.")
        }
    }

    @ViewBuilder
    private var root: some View {
        if model.mode == .personalize || model.mode == .restored {
            view(for: .aboutYou)
        } else {
            WelcomeStepView(
                model: model,
                onStart: { path.append(.aboutYou) },
                onRestore: { if !onRestore() { showingRestoreError = true } }
            )
            .onboardingExit(exitTitle, action: exit)
        }
    }

    @ViewBuilder
    private func view(for step: Step) -> some View {
        switch step {
        case .aboutYou:
            if model.mode == .restored {
                // Nothing to skip: Continue works without answers, and the targets are already back.
                AboutYouStepView(model: model, showsStepNumber: false) { path.append(.permissions) }
            } else {
                AboutYouStepView(model: model, showsStepNumber: showsStepNumbers) { path.append(.target) }
                    .onboardingExit(exitTitle, action: exit)
            }
        case .target:
            TargetStepView(
                model: model,
                showsStepNumber: showsStepNumbers,
                buttonTitle: model.mode == .personalize ? "Save" : "Continue"
            ) {
                if model.mode == .personalize {
                    onFinish()
                } else {
                    path.append(.permissions)
                }
            }
            .onboardingExit(exitTitle, action: exit)
        case .permissions:
            // First run has a Not Now per row here instead of Skip.
            PermissionsStepView(
                model: model,
                requestHealth: requestHealth,
                onReminderOn: onReminderOn,
                onFinish: onFinish
            )
            .toolbar {
                if model.mode == .rerun {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Cancel", action: onSkip)
                    }
                }
            }
        }
    }

    private func exit() {
        if isFirstRun {
            showingSkipAlert = true
        } else {
            onSkip()
        }
    }
}

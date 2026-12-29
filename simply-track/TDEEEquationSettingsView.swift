import SwiftUI

struct TDEEEquationSettingsView: View {
    @Bindable var profile: UserProfile

    @State private var leanBodyMassText: String = ""
    @State private var isFetchingFromHealth = false
    @State private var healthFetchMessage: String?
    @FocusState private var isLeanBodyMassFieldFocused: Bool

    private let healthReader = HealthBodyReader()

    private var leanBodyMassTextBinding: Binding<String> {
        Binding(
            get: { leanBodyMassText },
            set: { newValue in
                leanBodyMassText = newValue.filter { $0.isNumber || $0 == "." }
                profile.leanBodyMassKg = Double(leanBodyMassText)
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker("TDEE Equation", selection: $profile.tdeeEquation) {
                    ForEach(TDEEEquation.allCases) { equation in
                        Text(equation.title).tag(equation)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Choose Equation")
            }
            .pasaRowBackground()

            Section {
                ForEach(TDEEEquation.allCases) { equation in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(equation.title)
                            .font(.subheadline.weight(.semibold))
                        Text(equation.summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("About These Equations")
            }
            .pasaRowBackground()

            if profile.tdeeEquation == .katchMcArdle {
                Section {
                    HStack(spacing: 8) {
                        TextField("e.g. 60", text: leanBodyMassTextBinding)
#if os(iOS)
                            .keyboardType(.decimalPad)
#endif
                            .focused($isLeanBodyMassFieldFocused)
                        Text("kg")
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        Task { await fetchFromHealth() }
                    } label: {
                        if isFetchingFromHealth {
                            ProgressView()
                        } else {
                            Label("Fetch from Health", systemImage: "heart.text.square")
                        }
                    }
                    .disabled(isFetchingFromHealth)

                    if let healthFetchMessage {
                        Text(healthFetchMessage)
                            .font(.caption)
                            .foregroundStyle(Color.pasaBelow)
                    }
                } header: {
                    Text("Lean Body Mass")
                } footer: {
                    Text("Required for the Katch-McArdle equation. If Health has a stored Lean Body Mass value, tap \"Fetch from Health\" to use it automatically. Until a value is set, Mifflin-St Jeor is used instead.")
                }
                .pasaRowBackground()
            }
        }
        .pasaListBackground()
        .navigationTitle("TDEE Equation")
        .onAppear {
            leanBodyMassText = profile.leanBodyMassKg.map(formattedWeight) ?? ""
        }
        .onChange(of: profile.leanBodyMassKg) { _, newValue in
            guard !isLeanBodyMassFieldFocused else { return }
            leanBodyMassText = newValue.map(formattedWeight) ?? ""
        }
    }

    private func fetchFromHealth() async {
        isFetchingFromHealth = true
        healthFetchMessage = nil
        defer { isFetchingFromHealth = false }

        do {
            guard let kilograms = try await healthReader.readLeanBodyMassKg() else {
                healthFetchMessage = "No lean body mass to use. Add it in the Health app, or allow Pasa to read it in Settings › Health › Data Access & Devices › Pasa."
                return
            }
            profile.leanBodyMassKg = kilograms
            leanBodyMassText = formattedWeight(kilograms)
        } catch {
            healthFetchMessage = "Couldn't read lean body mass from Health: \(error.localizedDescription)"
        }
    }

    private func formattedWeight(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}

#Preview {
    NavigationStack {
        TDEEEquationSettingsView(profile: UserProfile())
    }
}

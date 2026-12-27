import SwiftUI
import SwiftData

/// Kitchen › Your Foods: how foods are saved, the Health import and the saved foods themselves.
struct YourFoodsSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(SettingsSaveController.self) private var saveController
    @Query(sort: \FoodCatalogItem.name) private var foodCatalog: [FoodCatalogItem]
    @Query(sort: \FoodEntry.consumedAt, order: .reverse) private var entries: [FoodEntry]
    @Query private var dishes: [Dish]

    let profile: UserProfile
    let hasHealthKitAccess: Bool
    let onRequestHealthKit: () async -> Void
    @Bindable var importModel: HealthFoodImportModel

    private var personalCatalog: [FoodCatalogItem] {
        foodCatalog.filter { $0.isUserAdded }
    }

    private var importBlockReason: ImportBlockReason? {
        ImportBlockReason.make(useHealthSync: profile.useHealthSync, hasAccess: hasHealthKitAccess)
    }

    private var canImportFoodsFromHealth: Bool {
        importBlockReason == nil && !importModel.isLoading
    }

    var body: some View {
        @Bindable var saveController = saveController

        List {
            Section {
                Toggle(isOn: Binding(
                    get: { profile.autoSaveToCatalog },
                    set: { profile.autoSaveToCatalog = $0 }
                )) {
                    Label {
                        Text("Save new foods automatically")
                    } icon: {
                        Image(systemName: "fork.knife")
                            .foregroundStyle(Color.pasaDaily)
                    }
                }
                .pasaRowBackground()
            } header: {
                Text("Saving")
            } footer: {
                Text("Foods you type in yourself are added to Your Foods, so you can find them in All Foods next time.")
            }

            Section("Apple Health") {
                Button {
                    Task {
                        await importModel.loadCandidates(
                            blockReason: importBlockReason,
                            existingCatalog: foodCatalog,
                            entries: entries,
                            dishNames: dishes.map(\.name)
                        )
                    }
                } label: {
                    HStack(spacing: 8) {
                        if importModel.isLoading {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Text(importModel.isLoading ? "Loading Health foods…" : "Import Foods from Health")
                    }
                }
                .disabled(!canImportFoodsFromHealth)
                .pasaRowBackground()

                switch importBlockReason {
                case .syncOff:
                    Text("Turn on Health sync in Settings, under Privacy & Sync, to import foods you've logged in other apps.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .pasaRowBackground()
                case .noAccess:
                    Text("Pasa needs Health access to read your foods.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .pasaRowBackground()
                    Button("Allow Health Access") {
                        Task { await onRequestHealthKit() }
                    }
                    .pasaRowBackground()
                case nil:
                    EmptyView()
                }

                if let message = importModel.statusMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .pasaRowBackground()
                }
            }

            Section("Foods") {
                if personalCatalog.isEmpty {
                    Text("No saved foods yet.")
                        .foregroundStyle(.secondary)
                        .pasaRowBackground()
                } else {
                    ForEach(personalCatalog) { item in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(item.name)
                                Text(item.defaultAmountDescription)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(Int(item.caloriesPerDefaultAmount)) cal")
                                .foregroundStyle(.secondary)
                        }
                        .pasaRowBackground()
                    }
                    .onDelete(perform: deletePersonalCatalogItems)
                }
            }
        }
        .pasaListBackground()
        .navigationTitle("Your Foods")
        .toolbar {
            if !personalCatalog.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
        }
        .sheet(isPresented: $importModel.showingSheet) {
            HealthKitCatalogImportSheet(candidates: importModel.candidates) { selected in
                let inserted = importModel.importItems(selected, existingCatalog: foodCatalog, into: modelContext)
                if inserted > 0 {
                    saveController.commitNow(modelContext)
                }
            }
            .tint(.accentColor)
        }
        .onDisappear { saveController.flush(modelContext) }
        .onChange(of: profile.autoSaveToCatalog) { _, _ in saveController.scheduleSave(modelContext) }
        .alert("Couldn't Save Settings", isPresented: $saveController.showingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveController.saveErrorMessage ?? "An unexpected error occurred while saving your settings.")
        }
    }

    private func deletePersonalCatalogItems(offsets: IndexSet) {
        let idsToDelete = offsets.map { personalCatalog[$0].id }
        for item in foodCatalog where idsToDelete.contains(item.id) {
            modelContext.delete(item)
        }
        saveController.scheduleSave(modelContext)
    }
}

private struct HealthKitCatalogImportSheet: View {
    @Environment(\.dismiss) private var dismiss

    let candidates: [HealthImportCandidate]
    let onImport: ([HealthImportCandidate]) -> Void

    @State private var selectedIDs: Set<String> = []

    var body: some View {
        NavigationStack {
            List(candidates) { candidate in
                Button {
                    toggleSelection(candidate)
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(candidate.name)
                            Text(candidate.amountDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(candidate.calories)) cal")
                            .foregroundStyle(.secondary)
                        Image(systemName: selectedIDs.contains(candidate.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selectedIDs.contains(candidate.id) ? Color.pasaWeekly : Color.secondary)
                    }
                    // Makes the whole row tappable, not only the text.
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pasaRowBackground()
            }
            .pasaListBackground()
            .overlay {
                if candidates.isEmpty {
                    Text("No new foods found from Health history.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Import from Health")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        onImport(candidates.filter { selectedIDs.contains($0.id) })
                        dismiss()
                    }
                    .disabled(selectedIDs.isEmpty)
                }
            }
        }
    }

    private func toggleSelection(_ candidate: HealthImportCandidate) {
        if selectedIDs.contains(candidate.id) {
            selectedIDs.remove(candidate.id)
        } else {
            selectedIDs.insert(candidate.id)
        }
    }
}

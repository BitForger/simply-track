//
//  LogEntriesView.swift
//  simply-track
//
//  Created by Noah on 9/17/26.
//

import SwiftUI

struct LogEntriesView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.editMode) private var editMode
    @State private var entryBeingEdited: FoodEntry?
    @State private var selectedEntryIDs = Set<UUID>()
    @ScaledMetric(relativeTo: .largeTitle) private var glyphSize: CGFloat = 44

    let entries: [FoodEntry]
    let useHealthSync: Bool
    let onAddEntry: () -> Void
    let onDeleteEntries: (IndexSet) -> Void
    let onEditEntry: (FoodEntry, EditableFoodEntryValues) -> Void
    let onLogAgain: (FoodEntry) -> Void

    private var todayEntries: [FoodEntry] {
        entries.filter { Calendar.current.isDateInToday($0.consumedAt) }
    }

    private var yesterdayDate: Date {
        Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    }

    private var todayCalories: Double {
        CalorieSummaryCalculator.dailyTotal(from: entries, on: .now)
    }

    private var yesterdayCalories: Double {
        CalorieSummaryCalculator.dailyTotal(from: entries, on: yesterdayDate)
    }

    private var yesterdayEntries: [FoodEntry] {
        entries.filter { Calendar.current.isDate($0.consumedAt, inSameDayAs: yesterdayDate) }
    }

    private var dietaryHistoryURLs: [URL] {
        [
            "x-apple-health://SampleType?type=HKQuantityTypeIdentifierDietaryEnergyConsumed",
            "x-apple-health://browse?query=Dietary Energy",
            "x-apple-health://"
        ].compactMap(URL.init(string:))
    }

    private var hasNoEntries: Bool {
        todayEntries.isEmpty && yesterdayEntries.isEmpty
    }

    private var isEditing: Bool {
        editMode?.wrappedValue.isEditing == true
    }

    var body: some View {
        List(selection: $selectedEntryIDs) {
            if !hasNoEntries {
                daySections
            }
        }
        .pasaListBackground()
        .overlay {
            if hasNoEntries {
                emptyState
            }
        }
#if os(iOS)
        .overlay(alignment: .bottomTrailing) {
            if #available(iOS 26.0, *) {
                Button {
                    openHealthDietaryHistory()
                } label: {
                    Label("Previous History", systemImage: "heart.text.square")
                        .pasaProminentLabel()
                }
                .buttonStyle(.glassProminent)
                .tint(.pasaDaily)
                .padding(.trailing, 16)
                .padding(.bottom, 20)
            }
        }
#endif
        .navigationTitle("Log")
        .sheet(item: $entryBeingEdited) { entry in
            EditFoodEntrySheet(entry: entry) { updatedValues in
                onEditEntry(entry, updatedValues)
            }
        }
        .toolbar {
#if os(iOS)
            if !hasNoEntries {
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }

            if isEditing {
                ToolbarItem(placement: .bottomBar) {
                    Button(role: .destructive) {
                        deleteSelectedEntries()
                    } label: {
                        Text(selectedEntryIDs.isEmpty ? "Delete Selected" : "Delete Selected (\(selectedEntryIDs.count))")
                    }
                    .disabled(selectedEntryIDs.isEmpty)
                }
            }
#endif
            ToolbarItem {
                Button(action: onAddEntry) {
                    Label("Add Entry", systemImage: "plus")
                }
            }
        }
        .onChange(of: isEditing) { _, editing in
            if !editing {
                selectedEntryIDs.removeAll()
            }
        }
    }

    @ViewBuilder
    private var daySections: some View {
        Section {
            if todayEntries.isEmpty {
                Text("Nothing logged today.")
                    .foregroundStyle(.secondary)
                    .pasaRowBackground()
            }

            ForEach(todayEntries) { entry in
                entryRow(entry)
            }
        } header: {
            dayHeader("Today", total: todayCalories, hasEntries: !todayEntries.isEmpty)
        }

        Section {
#if os(iOS)
            if yesterdayEntries.isEmpty {
                Text("Nothing logged yesterday.")
                    .foregroundStyle(.secondary)
                    .pasaRowBackground()
            } else {
                ForEach(yesterdayEntries) { entry in
                    entryRow(entry)
                }
            }

            if #unavailable(iOS 26.0) {
                Button {
                    openHealthDietaryHistory()
                } label: {
                    Label("Open in Health", systemImage: "heart.text.square")
                }
                .buttonStyle(.automatic)
                .pasaRowBackground()
            }
#else
            Text("Previous days are available in the Health app on iPhone.")
                .foregroundStyle(.secondary)
                .pasaRowBackground()
#endif
        } header: {
            dayHeader("Yesterday", total: yesterdayCalories, hasEntries: !yesterdayEntries.isEmpty)
        }
    }

    /// Shown when neither Today nor Yesterday has an entry.
    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text("No Meals Yet")
            } icon: {
                SteamTallyGlyph()
                    .frame(width: glyphSize, height: glyphSize)
            }
        } description: {
            Text(useHealthSync
                 ? "Meals you log today and yesterday show up here. Earlier days are in the Health app."
                 : "Meals you log today and yesterday show up here.")
        } actions: {
            Button(action: onAddEntry) {
                Text("Add Entry")
                    .pasaProminentLabel()
            }
            .buttonStyle(.borderedProminent)
#if os(iOS)
            if useHealthSync, #unavailable(iOS 26.0) {
                Button("Open in Health", action: openHealthDietaryHistory)
            }
#endif
        }
    }

    /// A section header with the day's total on the right. Reads as "Today, 1,240 cal".
    private func dayHeader(_ title: String, total: Double, hasEntries: Bool) -> some View {
        HStack {
            Text(title)
            Spacer()
            if hasEntries {
                Text("\(Int(total).formatted()) cal")
                    .fontDesign(.rounded)
                    .monospacedDigit()
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func entryRow(_ entry: FoodEntry) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(entry.foodName)
                Text(entry.amountDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("\(Int(entry.calories).formatted()) cal")
                    .fontDesign(.rounded)
                    .monospacedDigit()
                HStack(spacing: 3) {
                    if entry.isFromAppleHealth {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.pasaAbove)
                            .accessibilityHidden(true)
                    }
                    Text(entry.consumedAt, format: .dateTime.hour().minute())
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(entry.isFromAppleHealth ? "From Apple Health" : "")
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if !entry.isFromAppleHealth {
                Button {
                    onLogAgain(entry)
                } label: {
                    Label("Log Again", systemImage: "plus.circle")
                }
                .tint(.pasaDaily)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                deleteSingleEntry(entry)
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                beginEditing(entry)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.pasaWeekly)
        }
        .tag(entry.id)
        .pasaRowBackground()
    }

    private func openHealthDietaryHistory() {
        openNextDietaryURL(from: dietaryHistoryURLs)
    }

    private func beginEditing(_ entry: FoodEntry) {
        entryBeingEdited = entry
    }

    private func openNextDietaryURL(from candidates: [URL]) {
        guard let next = candidates.first else { return }
        let remaining = Array(candidates.dropFirst())

        openURL(next) { accepted in
            if !accepted {
                openNextDietaryURL(from: remaining)
            }
        }
    }

    private func deleteSingleEntry(_ entry: FoodEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        onDeleteEntries(IndexSet(integer: index))
    }

    private func deleteSelectedEntries() {
        let mappedOffsets = IndexSet(
            entries.enumerated().compactMap { selectedEntryIDs.contains($0.element.id) ? $0.offset : nil }
        )
        guard !mappedOffsets.isEmpty else { return }

        onDeleteEntries(mappedOffsets)
        selectedEntryIDs.removeAll()
    }
}

struct EditableFoodEntryValues {
    let foodName: String
    let amountDescription: String
    let calories: Double
    let consumedAt: Date
}

private struct EditFoodEntrySheet: View {
    @Environment(\.dismiss) private var dismiss

    let entry: FoodEntry
    let onSave: (EditableFoodEntryValues) -> Void

    @State private var foodName: String
    @State private var amountDescription: String
    @State private var caloriesText: String
    @State private var consumedAt: Date

    init(entry: FoodEntry, onSave: @escaping (EditableFoodEntryValues) -> Void) {
        self.entry = entry
        self.onSave = onSave
        _foodName = State(initialValue: entry.foodName)
        _amountDescription = State(initialValue: entry.amountDescription)
        _caloriesText = State(initialValue: String(Int(entry.calories.rounded())))
        _consumedAt = State(initialValue: entry.consumedAt)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Food name", text: $foodName)
                    TextField("Amount", text: $amountDescription)
                    TextField("Calories", text: $caloriesText)
#if os(iOS)
                        .keyboardType(.decimalPad)
#endif
                    if let message = validation.caloriesMessage {
                        Text(message)
                            .font(.caption)
                            .foregroundStyle(Color.pasaAbove)
                    }
                    DatePicker("Time", selection: $consumedAt)
                } footer: {
                    if let message = validation.missingFieldsMessage {
                        Text(message)
                    }
                }
                .pasaRowBackground()
            }
            .pasaListBackground()
            .navigationTitle("Edit Entry")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(!validation.isValid)
                }
            }
        }
    }

    private var validation: FoodEntryFormValidation {
        FoodEntryFormValidation(
            name: foodName,
            amount: amountDescription,
            caloriesText: caloriesText,
            allowsBlankHint: true
        )
    }

    private func save() {
        guard let calories = validation.validCalories else { return }
        onSave(
            EditableFoodEntryValues(
                foodName: foodName.trimmingCharacters(in: .whitespacesAndNewlines),
                amountDescription: amountDescription.trimmingCharacters(in: .whitespacesAndNewlines),
                calories: calories,
                consumedAt: consumedAt
            )
        )
        dismiss()
    }
}

// MARK: - Previews

#if DEBUG
private enum LogPreviewData {
    static func entry(_ name: String, _ amount: String, _ calories: Double, hour: Int, minute: Int = 0, daysAgo: Int = 0, fromHealth: Bool = false) -> FoodEntry {
        let calendar = Calendar.current
        let day = calendar.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
        let consumedAt = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        let id = UUID()
        return FoodEntry(
            id: id,
            foodName: name,
            amountDescription: amount,
            calories: calories,
            consumedAt: consumedAt,
            source: fromHealth ? FoodEntrySource.healthKit : FoodEntrySource.manual,
            healthKitSampleIdentifier: fromHealth ? id.uuidString : nil
        )
    }

    static let today = [
        entry("Pandesal", "1 piece", 240, hour: 7, minute: 15),
        entry("Health Entry", "Imported", 230, hour: 10, minute: 5, fromHealth: true),
        entry("Chicken adobo", "1 cup", 410, hour: 12, minute: 30)
    ]

    static let yesterday = [
        entry("Champorado", "1 bowl", 320, hour: 7, minute: 40, daysAgo: 1),
        entry("Turon", "2 pieces", 380, hour: 15, minute: 30, daysAgo: 1)
    ]
}

private func logPreview(_ entries: [FoodEntry], useHealthSync: Bool) -> some View {
    NavigationStack {
        LogEntriesView(
            entries: entries,
            useHealthSync: useHealthSync,
            onAddEntry: {},
            onDeleteEntries: { _ in },
            onEditEntry: { _, _ in },
            onLogAgain: { _ in }
        )
    }
}

#Preview("Today and Yesterday") {
    logPreview(LogPreviewData.today + LogPreviewData.yesterday, useHealthSync: true)
}

#Preview("Both empty") {
    logPreview([], useHealthSync: false)
}

#Preview("Both empty, Health sync on") {
    logPreview([], useHealthSync: true)
}

#Preview("Today empty") {
    logPreview(LogPreviewData.yesterday, useHealthSync: true)
}

#Preview("Yesterday empty") {
    logPreview(LogPreviewData.today, useHealthSync: true)
}
#endif

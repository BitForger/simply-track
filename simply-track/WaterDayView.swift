import SwiftUI

/// Log's one row for a day's water. Opens the day's drinks.
struct WaterDayRow: View {
    let entries: [WaterEntry]
    let day: Date
    let title: String
    let units: BodyUnits
    let onEdit: (WaterEntry, Double, Date) -> Void
    let onDelete: (UUID) -> Void

    private var total: Double {
        WaterTargetCalculator.dailyTotal(from: entries, on: day)
    }

    private var count: Int {
        WaterTargetCalculator.entries(entries, on: day).count
    }

    var body: some View {
        NavigationLink {
            WaterDayView(entries: entries, day: day, title: title, units: units, onEdit: onEdit, onDelete: onDelete)
        } label: {
            LabeledContent {
                Text(WaterVolume.text(milliliters: total, units: units))
                    .fontDesign(.rounded)
                    .monospacedDigit()
            } label: {
                Label {
                    VStack(alignment: .leading) {
                        Text("Water")
                        Text(count == 1 ? "1 time" : "\(count) times")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "drop.fill")
                        .foregroundStyle(Color.pasaWater)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .pasaRowBackground()
    }
}

/// Every drink of one day, newest first, to edit or delete.
struct WaterDayView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entryBeingEdited: WaterEntry?

    let entries: [WaterEntry]
    let day: Date
    let title: String
    let units: BodyUnits
    let onEdit: (WaterEntry, Double, Date) -> Void
    let onDelete: (UUID) -> Void

    private var dayEntries: [WaterEntry] {
        WaterTargetCalculator.entries(entries, on: day)
    }

    var body: some View {
        List {
            Section {
                ForEach(dayEntries) { entry in
                    row(entry)
                }
            } header: {
                HStack {
                    Text(title)
                    Spacer()
                    Text(WaterVolume.text(
                        milliliters: WaterTargetCalculator.dailyTotal(from: entries, on: day),
                        units: units
                    ))
                    .fontDesign(.rounded)
                    .monospacedDigit()
                }
                .textCase(nil)
                .accessibilityElement(children: .combine)
            }
        }
        .pasaListBackground()
        .navigationTitle("Water")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $entryBeingEdited) { entry in
            WaterAmountSheet(editing: entry, units: units) { onEdit(entry, $0, $1) }
                .tint(.accentColor)
        }
        .onChange(of: dayEntries.isEmpty) { _, isEmpty in
            if isEmpty { dismiss() }
        }
    }

    private func row(_ entry: WaterEntry) -> some View {
        Button {
            entryBeingEdited = entry
        } label: {
            LabeledContent {
                HStack(spacing: 3) {
                    if entry.source == FoodEntrySource.healthKit {
                        Image(systemName: "heart.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.pasaAbove)
                            .accessibilityHidden(true)
                    }
                    Text(entry.consumedAt, format: .dateTime.hour().minute())
                }
            } label: {
                Text(WaterVolume.text(milliliters: entry.milliliters, units: units))
                    .fontDesign(.rounded)
                    .foregroundStyle(Color.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(entry.source == FoodEntrySource.healthKit ? "From Apple Health" : "")
        .accessibilityHint("Edits this entry")
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                onDelete(entry.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Button {
                entryBeingEdited = entry
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(.pasaWeekly)
        }
        .pasaRowBackground()
    }
}

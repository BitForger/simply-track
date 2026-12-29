import SwiftUI

/// Fills in the body answers from Apple Health on a tap. Hidden where Health isn't available.
struct FillFromHealthButton: View {
    let onFill: (HealthBodyValues) -> Void

    @State private var isReading = false
    @State private var message: String?
    private let reader = HealthBodyReader()

    var body: some View {
        if HealthKitService.isHealthDataAvailable {
            Button {
                Task { await fill() }
            } label: {
                Label {
                    Text("Fill In from Apple Health")
                } icon: {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(Color.pasaAbove)
                }
            }
            .disabled(isReading)

            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func fill() async {
        isReading = true
        defer { isReading = false }

        let values = (try? await reader.read()) ?? HealthBodyValues()
        if values.isEmpty {
            message = "Nothing to fill in. Add these in the Health app, or allow Pasa to read them in Settings › Health › Data Access & Devices › Pasa."
        } else {
            message = nil
            onFill(values)
        }
    }
}

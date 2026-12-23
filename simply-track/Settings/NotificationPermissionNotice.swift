import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Why a reminder can't arrive on this device, with the button that fixes it.
struct NotificationPermissionNotice: View {
    /// The reminder is on but iOS hasn't been asked on this device.
    let needsPermission: Bool
    let message: String?
    let onAllow: () async -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        if needsPermission {
            Text("Allow notifications to get reminders on this device.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Allow Notifications") {
                Task { await onAllow() }
            }
            .font(.caption)
        } else if let message {
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Open Notification Settings") {
                openNotificationSettings()
            }
            .font(.caption)
        }
    }

    private func openNotificationSettings() {
#if canImport(UIKit)
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(settingsURL)
#endif
    }
}

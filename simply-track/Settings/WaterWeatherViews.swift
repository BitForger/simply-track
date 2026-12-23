import SwiftUI
import WeatherKit
#if canImport(UIKit)
import UIKit
#endif

/// Settings › Water › Adjust For › Heat where you are, with what's in its way.
struct WaterWeatherToggle: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(DayWeather.defaultsKey) private var weatherData: Data?
    @State private var wasDenied = false
    @State private var isAsking = false

    let profile: UserProfile
    private let weather = WaterWeather.shared

    var body: some View {
        Toggle(isOn: Binding(
            get: { weather.isOn(profile) },
            set: { isOn in
                if isOn {
                    Task { await turnOn() }
                } else {
                    profile.adjustsWaterForWeather = false
                    wasDenied = false
                }
            }
        )) {
            Text("Heat where you are")
            Text("Uses your approximate location")
        }
        .onAppear { weather.checkPermission() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            weather.checkPermission()
        }

        if weather.permission == .denied, wasDenied || profile.adjustsWaterForWeather {
            Text("Location is off for Pasa. Turn it on in Settings to use this.")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Open Settings") {
                openSettings()
            }
            .font(.caption)
        } else if weather.isOn(profile), DayWeather.cached(weatherData, on: .now) == nil {
            Text("Using your climate until today's weather is available.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// A refusal leaves the setting as it was, so it can't turn another device's switch off.
    private func turnOn() async {
        guard !isAsking else { return }
        isAsking = true
        defer { isAsking = false }

        let permission = await weather.requestPermission()
        wasDenied = permission == .denied
        guard permission == .allowed else { return }
        profile.adjustsWaterForWeather = true
        await weather.refresh()
    }

    private func openSettings() {
#if canImport(UIKit)
        guard let settingsURL = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(settingsURL)
#endif
    }
}

/// The Apple Weather mark and legal link, required wherever weather data shows.
struct WeatherAttributionView: View {
    private static let legalURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .footnote) private var markHeight: CGFloat = 12
    @State private var attribution: WeatherAttribution?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: markURL) { phase in
                if let image = phase.image {
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(height: markHeight)
                        .accessibilityLabel("Apple Weather")
                } else {
                    Text("\u{F8FF} Weather")
                        .accessibilityLabel("Apple Weather")
                }
            }
            Text("Pasa adjusts your water target using this weather.")
            Link("Legal", destination: attribution?.legalPageURL ?? Self.legalURL)
                .font(.footnote)
        }
        .task { attribution = try? await WeatherService.shared.attribution }
    }

    private var markURL: URL? {
        colorScheme == .dark ? attribution?.combinedMarkDarkURL : attribution?.combinedMarkLightURL
    }
}

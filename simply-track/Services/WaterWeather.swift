import CoreLocation
import Foundation
import Observation
import SwiftUI
import WeatherKit

/// Today's heat where this device is. It's all that's kept of a lookup: no coordinate or place.
nonisolated struct DayWeather: Codable, Equatable, Sendable {
    var day: Date
    var highTemperatureC: Double
    /// 0 to 100, at the hottest hour.
    var humidityPercent: Double

    static let defaultsKey = "waterWeather"

    /// Nil unless the stored weather is for `date`'s day. Views pass their `@AppStorage` data, so they all agree.
    static func cached(_ data: Data?, on date: Date, calendar: Calendar = .current) -> DayWeather? {
        guard let data,
              let weather = try? JSONDecoder().decode(DayWeather.self, from: data),
              calendar.isDate(weather.day, inSameDayAs: date) else { return nil }
        return weather
    }

    static func cached(on date: Date, defaults: UserDefaults) -> DayWeather? {
        cached(defaults.data(forKey: defaultsKey), on: date)
    }

    /// "91° and 65% humidity".
    static func caption(temperatureC: Double, humidityPercent: Double, units: BodyUnits) -> String {
        let degrees = units == .us ? temperatureC * 9 / 5 + 32 : temperatureC
        return "\(Int(degrees.rounded()))° and \(Int(humidityPercent.rounded()))% humidity"
    }
}

nonisolated struct WeatherReading: Equatable, Sendable {
    var temperatureC: Double
    var humidityPercent: Double
}

enum LocationPermission {
    case notAsked
    case allowed
    case denied
}

protocol WaterLocationProviding {
    var permission: LocationPermission { get }
    func requestPermission() async -> LocationPermission
    func currentLocation() async throws -> CLLocation
}

protocol WaterWeatherProviding {
    /// The hottest hour of `day`.
    func hottestHour(at location: CLLocation, on day: DateInterval) async throws -> WeatherReading
}

enum WaterWeatherError: Error {
    case noWeather
}

/// Fetches today's weather at most once a day, and only where location is already allowed.
@Observable
final class WaterWeather {
    static let shared = WaterWeather()
    static let failureKey = "waterWeatherFailedAt"
    static let retryDelay: TimeInterval = 3_600

    private(set) var permission: LocationPermission

    @ObservationIgnored private let location: any WaterLocationProviding
    @ObservationIgnored private let provider: any WaterWeatherProviding
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var inFlight: Task<Void, Never>?

    init(
        location: any WaterLocationProviding = SystemWaterLocation(),
        provider: any WaterWeatherProviding = WeatherKitProvider(),
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = { .now }
    ) {
        self.location = location
        self.provider = provider
        self.defaults = defaults
        self.now = now
        permission = location.permission
    }

    nonisolated deinit {}

    /// The setting is shared between devices, but it only works on one that allows location.
    func isOn(_ profile: UserProfile) -> Bool {
        profile.adjustsWaterForWeather && permission == .allowed
    }

    func checkPermission() {
        permission = location.permission
    }

    /// The only call that may show the location prompt. For the Settings switch.
    func requestPermission() async -> LocationPermission {
        permission = await location.requestPermission()
        return permission
    }

    func refresh() async {
        if let inFlight { return await inFlight.value }
        let task = Task { await fetch() }
        inFlight = task
        await task.value
        inFlight = nil
    }

    private func fetch() async {
        checkPermission()
        guard permission == .allowed else {
            defaults.removeObject(forKey: DayWeather.defaultsKey)
            return
        }

        let date = now()
        guard DayWeather.cached(on: date, defaults: defaults) == nil,
              let day = Calendar.current.dateInterval(of: .day, for: date) else { return }
        if let failed = defaults.object(forKey: Self.failureKey) as? Date,
           (0..<Self.retryDelay).contains(date.timeIntervalSince(failed)) {
            return
        }

        do {
            let here = try await location.currentLocation()
            let reading = try await provider.hottestHour(at: here, on: day)
            let weather = DayWeather(
                day: day.start,
                highTemperatureC: reading.temperatureC,
                humidityPercent: reading.humidityPercent
            )
            defaults.set(try JSONEncoder().encode(weather), forKey: DayWeather.defaultsKey)
            defaults.removeObject(forKey: Self.failureKey)
        } catch {
            // Not printed: a location or weather error can name the place.
            defaults.set(date, forKey: Self.failureKey)
        }
    }
}

/// Approximate, when-in-use, one reading at a time.
final class SystemWaterLocation: NSObject, WaterLocationProviding {
    private lazy var manager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        manager.delegate = self
        return manager
    }()
    private var permissionWaiters: [CheckedContinuation<LocationPermission, Never>] = []
    private var locationWaiters: [CheckedContinuation<CLLocation, any Error>] = []

    nonisolated deinit {}

    var permission: LocationPermission {
        switch manager.authorizationStatus {
        case .notDetermined: .notAsked
        case .authorizedAlways, .authorizedWhenInUse: .allowed
        default: .denied
        }
    }

    func requestPermission() async -> LocationPermission {
        guard permission == .notAsked else { return permission }
        return await withCheckedContinuation { continuation in
            permissionWaiters.append(continuation)
            manager.requestWhenInUseAuthorization()
        }
    }

    func currentLocation() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            locationWaiters.append(continuation)
            manager.requestLocation()
        }
    }

    private func finishLocation(_ result: Result<CLLocation, any Error>) {
        let waiters = locationWaiters
        locationWaiters = []
        waiters.forEach { $0.resume(with: result) }
    }
}

extension SystemWaterLocation: @preconcurrency CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        // Also called when the manager is made, before anyone has answered.
        guard permission != .notAsked else { return }
        let waiters = permissionWaiters
        permissionWaiters = []
        waiters.forEach { $0.resume(returning: permission) }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        if let location = locations.last {
            finishLocation(.success(location))
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        finishLocation(.failure(error))
    }
}

/// Hourly rather than daily: the daily forecast only has the lowest and highest humidity, not the one
/// that goes with the high.
struct WeatherKitProvider: WaterWeatherProviding {
    func hottestHour(at location: CLLocation, on day: DateInterval) async throws -> WeatherReading {
        let hours = try await WeatherService.shared.weather(
            for: location,
            including: .hourly(startDate: day.start, endDate: day.end)
        )
        let today = hours.forecast.filter { $0.date >= day.start && $0.date < day.end }
        guard let hottest = today.max(by: { $0.temperature < $1.temperature }) else {
            throw WaterWeatherError.noWeather
        }
        return WeatherReading(
            temperatureC: hottest.temperature.converted(to: .celsius).value,
            humidityPercent: hottest.humidity * 100
        )
    }
}

/// Looks the weather up on return to the app, and when it's switched on.
private struct WaterWeatherRefresher: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    let isWanted: Bool

    func body(content: Content) -> some View {
        content
            .task(id: isWanted) { await refresh() }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                Task { await refresh() }
            }
    }

    private func refresh() async {
        guard isWanted else { return }
        await WaterWeather.shared.refresh()
    }
}

extension View {
    func waterWeatherRefresh(profile: UserProfile?) -> some View {
        modifier(WaterWeatherRefresher(
            isWanted: profile.map {
                $0.tracksWater && $0.adjustsWaterForWeather && $0.customWaterTargetMl == nil
            } ?? false
        ))
    }
}

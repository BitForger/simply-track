import CoreLocation
import XCTest
import SwiftData
@testable import simply_track

private final class FakeLocation: WaterLocationProviding {
    var permission: LocationPermission = .allowed
    var answer: LocationPermission = .allowed
    var prompts = 0
    var lookups = 0
    var fails = false

    nonisolated deinit {}

    func requestPermission() async -> LocationPermission {
        prompts += 1
        permission = answer
        return answer
    }

    func currentLocation() async throws -> CLLocation {
        lookups += 1
        if fails { throw WaterWeatherError.noWeather }
        return CLLocation(latitude: 14.5995, longitude: 120.9842)
    }
}

private final class FakeProvider: WaterWeatherProviding {
    var reading = WeatherReading(temperatureC: 33, humidityPercent: 70)
    var calls = 0
    var fails = false

    nonisolated deinit {}

    func hottestHour(at location: CLLocation, on day: DateInterval) async throws -> WeatherReading {
        calls += 1
        if fails { throw WaterWeatherError.noWeather }
        return reading
    }
}

@MainActor
final class WaterWeatherTests: XCTestCase {
    private let suite = "WaterWeatherTests"
    private var defaults: UserDefaults!
    private var location: FakeLocation!
    private var provider: FakeProvider!
    private var now = Date.now

    override func setUp() async throws {
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        location = FakeLocation()
        provider = FakeProvider()
        now = Calendar.current.startOfDay(for: .now).addingTimeInterval(9 * 3_600)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func service() -> WaterWeather {
        WaterWeather(location: location, provider: provider, defaults: defaults, now: { [unowned self] in now })
    }

    private var cached: DayWeather? { DayWeather.cached(on: now, defaults: defaults) }

    func testWeatherIsCachedForItsDayOnly() async {
        await service().refresh()

        let today = Calendar.current.startOfDay(for: now)
        XCTAssertEqual(cached, DayWeather(day: today, highTemperatureC: 33, humidityPercent: 70))
        let tomorrow = now.addingTimeInterval(86_400)
        XCTAssertNil(DayWeather.cached(on: tomorrow, defaults: defaults))
    }

    func testRefreshesOnceADay() async {
        let weather = service()
        await weather.refresh()
        now.addTimeInterval(6 * 3_600)
        await weather.refresh()
        await service().refresh()
        XCTAssertEqual(provider.calls, 1)
        XCTAssertEqual(location.lookups, 1)

        now.addTimeInterval(86_400)
        await weather.refresh()
        XCTAssertEqual(provider.calls, 2)
    }

    func testRefreshesAtTheSameTimeLookUpOnce() async {
        let weather = service()
        async let first: Void = weather.refresh()
        async let second: Void = weather.refresh()
        _ = await (first, second)

        XCTAssertEqual(provider.calls, 1)
    }

    func testAFailureIsRetriedNoSoonerThanAnHourLater() async {
        for failLocation in [true, false] {
            defaults.removePersistentDomain(forName: suite)
            location.fails = failLocation
            provider.fails = !failLocation
            location.lookups = 0

            await service().refresh()
            now.addTimeInterval(3_599)
            await service().refresh()
            XCTAssertEqual(location.lookups, 1)
            XCTAssertNil(cached)

            location.fails = false
            provider.fails = false
            now.addTimeInterval(1)
            await service().refresh()
            XCTAssertEqual(location.lookups, 2)
            XCTAssertNotNil(cached)
        }
    }

    func testRefreshNeverPrompts() async {
        location.permission = .notAsked
        await service().refresh()

        XCTAssertEqual(location.prompts, 0)
        XCTAssertEqual(location.lookups, 0)
        XCTAssertNil(cached)
    }

    func testDeniedLooksNothingUpAndDropsTheCache() async {
        let weather = service()
        await weather.refresh()
        location.permission = .denied
        await weather.refresh()

        XCTAssertNil(cached)
        XCTAssertEqual(location.lookups, 1)
        XCTAssertEqual(location.prompts, 0)
    }

    func testTheSwitchIsOnOnlyWhereLocationIsAllowed() async {
        let profile = UserProfile(tracksWater: true, adjustsWaterForWeather: true)
        location.permission = .notAsked
        location.answer = .denied
        let weather = service()
        XCTAssertFalse(weather.isOn(profile))

        let answer = await weather.requestPermission()
        XCTAssertEqual(answer, .denied)
        XCTAssertFalse(weather.isOn(profile))

        location.permission = .allowed
        weather.checkPermission()
        XCTAssertTrue(weather.isOn(profile))
    }

    func testOnlyTheDayTemperatureAndHumidityAreStored() async throws {
        await service().refresh()

        let stored = try XCTUnwrap(defaults.persistentDomain(forName: suite))
        XCTAssertEqual(Array(stored.keys), [DayWeather.defaultsKey])
        let data = try XCTUnwrap(stored[DayWeather.defaultsKey] as? Data)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(fields.keys), ["day", "highTemperatureC", "humidityPercent"])

        defaults.removePersistentDomain(forName: suite)
        provider.fails = true
        await service().refresh()
        let afterFailure = try XCTUnwrap(defaults.persistentDomain(forName: suite))
        XCTAssertEqual(Array(afterFailure.keys), [WaterWeather.failureKey])
        XCTAssertTrue(afterFailure[WaterWeather.failureKey] is Date)
    }
}

@MainActor
final class WaterWeatherTargetTests: XCTestCase {
    private func profile(usesWeather: Bool = true) -> UserProfile {
        UserProfile(tracksWater: true, adjustsWaterForWeather: usesWeather)
    }

    private func weather(_ temperature: Double, _ humidity: Double) -> DayWeather {
        DayWeather(day: Calendar.current.startOfDay(for: .now), highTemperatureC: temperature, humidityPercent: humidity)
    }

    private func target(_ profile: UserProfile, _ weather: DayWeather?) -> WaterTarget {
        WaterTargetCalculator.target(for: profile, activeCaloriesToday: 0, weather: weather)
    }

    func testWeatherStandsInForTheClimate() {
        let profile = profile()
        profile.waterClimate = .warm

        XCTAssertEqual(target(profile, weather(25, 60)).heat, 250)
        XCTAssertEqual(target(profile, weather(33, 70)).heat, 800)
        XCTAssertEqual(target(profile, nil).heat, 500)
    }

    func testTheClimateIsUsedWithTheSwitchOff() {
        let profile = profile(usesWeather: false)
        XCTAssertEqual(target(profile, weather(33, 70)).heat, 0)
    }

    func testAColdDayAddsNothing() {
        let profile = profile()
        profile.waterClimate = .hot

        XCTAssertEqual(target(profile, weather(2, 40)).heat, 0)
        XCTAssertEqual(target(profile, weather(2, 40)).total, 2_250)
    }

    func testReadingsAreClamped() {
        let profile = profile()

        XCTAssertEqual(target(profile, weather(60, 180)), target(profile, weather(45, 100)))
        XCTAssertEqual(target(profile, weather(-30, -5)), target(profile, weather(0, 0)))
    }

    func testSweatAndTheCapStillApply() {
        let profile = profile()
        profile.sweatLevel = .heavy

        XCTAssertEqual(target(profile, weather(29, 65)).heat, 750)
        XCTAssertEqual(target(profile, weather(45, 100)).heat, 1_500)
    }

    func testWidgetTargetForLaterDaysIgnoresTheWeather() {
        let profile = profile()
        let snapshot = WaterWidgetSync.snapshot(
            profile: profile, entries: [], activeCalories: 0, units: .metric, weather: weather(33, 70), now: .now
        )

        XCTAssertEqual(snapshot.targetMl, 3_050)
        XCTAssertEqual(snapshot.baseTargetMl, 2_250)
    }

    func testRemindersPlanWithTheCachedWeather() throws {
        let suite = "WaterWeatherTargetTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let schema = Schema(SimplyTrackSchemaV11.models)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        container.mainContext.insert(profile())
        defaults.set(try JSONEncoder().encode(weather(33, 70)), forKey: DayWeather.defaultsKey)

        let input = try XCTUnwrap(WaterReminderRefresh.input(context: container.mainContext, defaults: defaults))

        XCTAssertEqual(input.target, 3_050)
    }
}

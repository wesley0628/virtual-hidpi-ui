import Foundation

@MainActor
final class FakeDisplay: DisplayBackend {
    var didEnd: (() -> Void)?
    var reading: LiveMode?
    var failures = 0
    var starts = 0
    var repairs = 0
    var stops = 0
    private var lastRate: RefreshRate = .hz60

    func start(_ plan: DisplayPlan) async throws -> LiveMode {
        starts += 1
        if failures > 0 {
            failures -= 1
            throw DisplayFailure("模拟创建失败")
        }
        lastRate = plan.refreshRate
        let result = LiveMode(size: plan.size, pixels: plan.size.pixels, rate: lastRate.hertz)
        reading = result
        return result
    }
    func stop() { stops += 1; reading = nil }
    func inspect(repair: Bool) throws -> LiveMode {
        guard var result = reading else { throw DisplayFailure("无显示器") }
        if result.hidpi, let rate = result.nominalRate { lastRate = rate }
        if repair && !result.hidpi {
            result.pixels = result.size.pixels
            result.rate = lastRate.hertz
            repairs += 1
            reading = result
        }
        return result
    }
}

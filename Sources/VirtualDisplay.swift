// Adapted from Lawrence Hui's virtual-hidpi (MIT). See LICENSE.
// The display is owned by this process and never installed as a separate daemon.
import Foundation
import CoreGraphics

@MainActor
final class VirtualDisplay: DisplayBackend {
    var didEnd: (() -> Void)?
    private var display: CGVirtualDisplay?
    private var previousMain: CGDirectDisplayID = 0
    private var plan = DisplayPlan()
    private var offered: [Resolution] = []
    private var generation = 0
    private var id: CGDirectDisplayID { display?.displayID ?? 0 }

    #if TESTING
    // Keep the integration test independent of a user's existing virtual display.
    static let product: UInt32 = 0x12e1
    private let name = "HiDPI Refresh Test"
    #else
    static let product: UInt32 = 0x1234
    private let name = "Virtual HiDPI"
    #endif

    static var available: Bool {
        ["CGVirtualDisplayDescriptor", "CGVirtualDisplaySettings", "CGVirtualDisplayMode", "CGVirtualDisplay"]
            .allSatisfy { NSClassFromString($0) != nil }
    }

    func start(_ requested: DisplayPlan) async throws -> LiveMode {
        guard Self.available else { throw DisplayFailure("此版本的 macOS 未提供虚拟显示器接口。") }
        if let issue = requested.size.problem() { throw DisplayFailure(issue) }
        if display != nil && plan.role == requested.role && offered.contains(requested.size) {
            // Most changes can be applied without disconnecting a remote desktop.
            plan = requested
        } else {
            if display != nil {
                stop()
                try await Task.sleep(nanoseconds: 450_000_000)
            }
            do { try create(requested) }
            catch { stop(); throw error }
        }
        let token = generation
        var issue = "macOS 尚未识别虚拟显示器。"
        // Mode enumeration, fallback display removal and WindowServer's initial
        // mode selection can happen in separate reconfiguration callbacks.
        let delays: [UInt64] = [220, 300, 420, 580, 720, 940, 1100]
        for (attempt, delay) in delays.enumerated() {
            try await Task.sleep(nanoseconds: delay * 1_000_000)
            guard generation == token, display != nil else { throw DisplayFailure("虚拟显示器已断开。") }
            do {
                // Some systems expose only one rate when multiple timings share a size.
                // Re-advertise the selected rate in place before giving up.
                if attempt == 2, hidpiMode(for: requested.size) == nil {
                    guard publish([requested.refreshRate]) else {
                        throw DisplayFailure("系统不支持 \(requested.refreshRate.label) 的显示模式。")
                    }
                    continue
                }
                _ = try apply(size: requested.size)
                try await Task.sleep(nanoseconds: 180_000_000)
                guard generation == token else { throw DisplayFailure("虚拟显示器已断开。") }
                let mode = try read()
                if mode.matches(size: requested.size, rate: requested.refreshRate), layoutReady { return mode }
                issue = "未能应用 \(requested.size.text) 的 2×、\(requested.refreshRate.label) 模式。系统报告 \(mode.size.text)、\(mode.rateText)。"
            } catch is CancellationError { throw CancellationError() }
            catch { issue = error.localizedDescription }
        }
        let tip = requested.refreshRate == .hz120 ? "请尝试 60 Hz 或降低分辨率。" : "请尝试其他分辨率或使用扩展显示器。"
        throw DisplayFailure(issue + "\n" + tip)
    }

    private func create(_ requested: DisplayPlan) throws {
        previousMain = CGMainDisplayID()
        if requested.role == .mirror && CGDisplayIsInMirrorSet(previousMain) != 0 {
            throw DisplayFailure("主屏幕已在镜像组中。请先在系统设置中停止镜像，或选择扩展显示器。")
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 64)
        var count: UInt32 = 0
        if CGGetOnlineDisplayList(64, &ids, &count) == .success,
           ids.prefix(Int(count)).contains(where: {
               CGDisplayVendorNumber($0) == 0x3456 && CGDisplayModelNumber($0) == Self.product
           }) {
            throw DisplayFailure("检测到另一个 Virtual HiDPI 显示器。请先停止已运行的应用或命令行服务。")
        }
        plan = requested
        offered = requested.modes
        generation += 1
        let token = generation
        let descriptor = CGVirtualDisplayDescriptor()
        descriptor.queue = DispatchQueue.main
        descriptor.name = name
        descriptor.vendorID = 0x3456
        descriptor.productID = Self.product
        // Separate identities prevent macOS from reusing the mirror arrangement in extended mode.
        descriptor.serialNum = requested.role == .extend ? 0x484401 : 0x484402
        descriptor.maxPixelsWide = UInt32(offered.map(\.pixels.width).max()!)
        descriptor.maxPixelsHigh = UInt32(offered.map(\.pixels.height).max()!)
        let size = requested.size
        let mm = 600.0 / Double(max(size.width, size.height))
        descriptor.sizeInMillimeters = CGSize(width: max(1.0, Double(size.width)*mm),
                                              height: max(1.0, Double(size.height)*mm))
        descriptor.terminationHandler = { [weak self] _, _ in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == token else { return }
                self.stop()
                self.didEnd?()
            }
        }
        guard let screen = CGVirtualDisplay(descriptor: descriptor), screen.displayID != 0 else {
            throw DisplayFailure("无法创建虚拟显示器。请确认当前系统支持该分辨率，并检查其他虚拟屏软件。")
        }
        display = screen
        // Publish both rates for each logical size. The preferred timing comes first.
        let rates = [requested.refreshRate] + RefreshRate.allCases.filter { $0 != requested.refreshRate }
        guard publish(rates) || publish([requested.refreshRate]) else {
            throw DisplayFailure("macOS 拒绝了 \(requested.size.text)、\(requested.refreshRate.label) 的显示模式。")
        }
    }

    private func publish(_ rates: [RefreshRate]) -> Bool {
        guard let display else { return false }
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = 1
        let modes: [CGVirtualDisplayMode] = rates.flatMap { rate in
            offered.compactMap {
                CGVirtualDisplayMode(width: UInt32($0.width), height: UInt32($0.height), refreshRate: rate.hertz)
            }
        }
        guard modes.count == offered.count * rates.count else { return false }
        settings.modes = modes
        return display.apply(settings)
    }

    private var needsMirror: Bool {
        plan.role == .mirror && previousMain != 0 && previousMain != id &&
            CGDisplayIsOnline(previousMain) != 0 && CGDisplayMirrorsDisplay(previousMain) != id
    }

    private var layoutReady: Bool {
        if plan.role == .mirror { return !needsMirror && CGMainDisplayID() == id }
        // WindowServer may restore a mirror group created in System Settings.
        // Keep that arrangement. Only an explicit mirror request changes the layout.
        return true
    }

    private func read() throws -> LiveMode {
        guard id != 0, let mode = CGDisplayCopyDisplayMode(id) else { throw DisplayFailure("无法读取虚拟显示器的当前分辨率。") }
        return LiveMode(size: Resolution(mode.width, mode.height),
                        pixels: Resolution(mode.pixelWidth, mode.pixelHeight), rate: mode.refreshRate,
                        mirrored: CGDisplayIsInMirrorSet(id) != 0)
    }

    private func hidpiMode(for size: Resolution) -> CGDisplayMode? {
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = (CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode]) ?? []
        return modes.first {
            $0.width == size.width && $0.height == size.height &&
            $0.pixelWidth == size.width*2 && $0.pixelHeight == size.height*2 &&
            plan.refreshRate.matches($0.refreshRate)
        }
    }

    private func apply(size: Resolution) throws -> LiveMode {
        let old = try read()
        let updateMode = !old.matches(size: size, rate: plan.refreshRate)
        guard updateMode || !layoutReady else { return old }
        let mode = updateMode ? hidpiMode(for: size) : nil
        if updateMode && mode == nil {
            throw DisplayFailure("没有找到 \(size.text)、\(plan.refreshRate.label) 的 2× HiDPI 模式。")
        }
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else {
            throw DisplayFailure("无法开始配置显示器。")
        }
        func check(_ error: CGError) throws {
            if error != .success {
                CGCancelDisplayConfiguration(config)
                throw DisplayFailure("无法配置显示器（错误 \(error.rawValue)）。")
            }
        }
        if let mode { try check(CGConfigureDisplayWithDisplayMode(config, id, mode, nil)) }
        if plan.role == .mirror {
            try check(CGConfigureDisplayOrigin(config, id, 0, 0))
            if needsMirror { try check(CGConfigureDisplayMirrorOfDisplay(config, previousMain, id)) }
        }
        let result = CGCompleteDisplayConfiguration(config, .forSession)
        guard result == .success else { throw DisplayFailure("系统拒绝了显示器配置（错误 \(result.rawValue)）。") }
        return try read()
    }

    func inspect(repair: Bool) throws -> LiveMode {
        let mode = try read()
        if mode.hidpi {
            if let rate = mode.nominalRate { plan.refreshRate = rate }
            if offered.contains(mode.size) { plan.choose(mode.size) }
            return mode
        }
        guard repair else { return mode }
        // Recover 2× at the last active refresh rate if a client resets the scale.
        return try apply(size: hidpiMode(for: mode.size) != nil ? mode.size : plan.size)
    }

    func stop() {
        generation += 1
        if id != 0, plan.role == .mirror, previousMain != 0,
           CGDisplayIsOnline(previousMain) != 0, CGDisplayMirrorsDisplay(previousMain) == id {
            var config: CGDisplayConfigRef?
            if CGBeginDisplayConfiguration(&config) == .success, let config {
                if CGConfigureDisplayMirrorOfDisplay(config, previousMain, kCGNullDirectDisplay) == .success &&
                   CGConfigureDisplayOrigin(config, previousMain, 0, 0) == .success {
                    CGCompleteDisplayConfiguration(config, .forSession)
                } else {
                    CGCancelDisplayConfiguration(config)
                }
            }
        }
        display = nil
        offered.removeAll()
    }
}

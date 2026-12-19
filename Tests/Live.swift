import Foundation
import AppKit
import CoreGraphics

// Optional integration test. Uses only extended mode, with no login items or user preferences.
// The virtual display disappears when its owner exits, including on timeout.
@main
@MainActor
struct LiveTest {
    struct Screen: Equatable {
        let id: CGDirectDisplayID
        let isMain: Bool
        let mirror: CGDirectDisplayID
        let logical: Resolution
        let pixels: Resolution
        let vendor: UInt32
        let product: UInt32
        let refreshRate: Double
        let bounds: CGRect
        var fallback: Bool { vendor == 0x756e6b6e && product == 0x76697274 }
        init(_ id: CGDirectDisplayID) {
            self.id = id
            vendor = CGDisplayVendorNumber(id)
            product = CGDisplayModelNumber(id)
            bounds = CGDisplayBounds(id)
            isMain = CGMainDisplayID() == id
            mirror = CGDisplayMirrorsDisplay(id)
            let mode = CGDisplayCopyDisplayMode(id)
            refreshRate = mode?.refreshRate ?? 0
            logical = Resolution(mode?.width ?? 0, mode?.height ?? 0)
            pixels = Resolution(mode?.pixelWidth ?? 0, mode?.pixelHeight ?? 0)
        }
        // A headless Mac re-creates its fallback display with a fresh ID.
        static func == (a: Screen, b: Screen) -> Bool {
            (a.id == b.id || (a.fallback && b.fallback)) && a.vendor == b.vendor &&
            a.product == b.product && a.isMain == b.isMain && a.mirror == b.mirror &&
            a.logical == b.logical && a.pixels == b.pixels && a.refreshRate == b.refreshRate &&
            a.bounds == b.bounds
        }
    }
    static func screens() -> [Screen] {
        var ids = [CGDirectDisplayID](repeating:0, count:64)
        var count: UInt32 = 0
        precondition(CGGetOnlineDisplayList(64, &ids, &count) == .success)
        return ids.prefix(Int(count)).sorted().map(Screen.init)
    }
    static func main() {
        guard CommandLine.arguments.contains("--extended-screen") else {
            print("Explicit opt-in required. See README.md.")
            exit(2)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        DispatchQueue.global().asyncAfter(deadline: .now()+16) { _exit(124) }
        Task {
            let original = screens()
            print("Before", original)
            let backend = VirtualDisplay()
            var failed = false
            do {
                var plan = DisplayPlan()
                let requested = original.first(where: \.isMain)?.logical == Resolution(2560,1440)
                    ? Resolution(2560,1440) : .standard
                var testID: CGDirectDisplayID?
                for rate in [RefreshRate.hz120, .hz60, .hz120] {
                    plan.choose(requested)
                    plan.refreshRate = rate
                    let mode = try await backend.start(plan)
                    let connected = screens()
                    print("Requested \(requested.text) \(rate.label), observed \(mode.size.text) -> \(mode.pixels.text), \(mode.rateText).")
                    guard mode.matches(size: requested, rate: rate),
                          let added = connected.first(where: { $0.vendor == 0x3456 && $0.product == VirtualDisplay.product }),
                          added.pixels == requested.pixels, rate.matches(added.refreshRate) else {
                        throw DisplayFailure("Requested 2× timing did not activate.")
                    }
                    if let testID, added.id != testID { throw DisplayFailure("Unexpected display reconnection.") }
                    testID = added.id
                    print("Test display", added.id, "main", added.isMain, "mirrors", added.mirror)
                    if mode.mirrored || added.isMain {
                        print("Verified the requested timing. Skipping rate changes on a shared or main screen.")
                        break
                    }
                    guard original.allSatisfy(connected.contains), connected.count == original.count + 1 else {
                        throw DisplayFailure("Unexpected change to other displays.")
                    }
                }
            } catch {
                print("Failed:",error.localizedDescription)
                failed = true
            }
            backend.stop()
            for _ in 1...20 {
                try? await Task.sleep(nanoseconds: 200_000_000)
                if screens() == original { break }
            }
            print("After", screens())
            guard screens() == original else { print("Display list did not recover promptly."); exit(1) }
            print("Original display configuration restored.")
            exit(failed ? 1 : 0)
        }
        app.run()
    }
}

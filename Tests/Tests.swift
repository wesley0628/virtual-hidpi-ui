import Foundation
import CoreGraphics

@main
@MainActor
struct Tests {
    static var count = 0
    static func verify(_ value: @autoclosure () -> Bool, _ description: String,
                       file: StaticString = #file, line: UInt = #line) {
        precondition(value(), description, file: file, line: line)
        count += 1
    }

    static func main() async {
        verify(Resolution.parse(" 2560", "1440 ") == Resolution(2560,1440), "parse integer")
        for invalid in ["","0","-512","12.3","400px"," ", "99999999999999999999999999999"] {
            let parsed = Resolution.parse(invalid, "1000")
            verify(parsed == nil || parsed!.problem() != nil, "invalid width: \(invalid)")
        }
        verify(Resolution(640,0).problem() != nil, "zero height")
        verify(Resolution(Int.max, Int.max).problem() != nil, "reject re-scaling overflow")
        verify(Resolution(32000,32000).problem(memory: 1_000_000_000) != nil, "backing store would exceed RAM")
        verify(Resolution(5120,2160).problem(memory: 8_000_000_000) == nil, "no 4K cap")
        verify(Resolution(3440,1440).pixels.text == "6880 × 2880", "custom pixel output")
        let legacy = Data(#"{"role":"镜像到主屏幕","size":{"width":2560,"height":1600},"aspect":"16:10"}"#.utf8)
        let old = try! JSONDecoder().decode(DisplayPlan.self, from: legacy)
        verify(old.refreshRate == .hz60 && old.size == Resolution(2560,1600) && old.role == .mirror &&
               old.aspect == .laptop, "read legacy 1.0 settings at 60 Hz")
        let legacyCustom = Data(#"{"role":"扩展显示器","size":{"width":2456,"height":1228},"aspect":"16:9"}"#.utf8)
        let migratedCustom = try! JSONDecoder().decode(DisplayPlan.self, from: legacyCustom)
        verify(migratedCustom.custom && migratedCustom.customSize == Resolution(2456,1228),
               "migrate a previously active custom size")
        verify(RefreshRate.hz120.matches(119.88) && RefreshRate.hz60.matches(59.94), "fractional timings")
        verify(!RefreshRate.hz120.matches(0) && !RefreshRate.hz120.matches(60) &&
               !RefreshRate.hz120.matches(90), "unknown or wrong rates fail validation")
        let hz120 = LiveMode(size: .standard, pixels: Resolution.standard.pixels, rate: 120)
        verify(hz120.matches(size: .standard, rate: .hz120) && !hz120.matches(size: .standard, rate: .hz60),
               "same size at a different refresh rate requires a real mode change")
        verify(!LiveMode(size: .standard, pixels: .standard, rate: 120).matches(size: .standard, rate: .hz120),
               "1× does not satisfy a 120 Hz HiDPI request")
        for group in Aspect.allCases {
            let ratio = group.rawValue.split(separator: ":").map { Int($0)! }
            verify(group.sizes.count == 5, "five choices")
            for size in group.sizes {
                verify(size.width*ratio[1] == size.height*ratio[0], "preset aspect")
                for orientation in [size,size.flipped] {
                    var plan = DisplayPlan()
                    plan.refreshRate = .hz120
                    plan.choose(orientation)
                    verify(plan.aspect == group, "recognized preset")
                    verify(plan.choices.contains(orientation), "orientation")
                    verify(plan.modes.first == orientation && plan.modes.count == 5 &&
                           Set(plan.modes).count == 5, "requested mode first, no duplicates")
                    plan.setAspect(.photo)
                    verify(plan.refreshRate == .hz120, "keep refresh rate through aspect and orientation choices")
                    verify(plan.size.portrait == orientation.portrait, "changing group preserves orientation")
                }
            }
        }
        var plan = DisplayPlan()
        plan.choose(Resolution(3440,1440))
        verify(plan.custom && plan.customSize == Resolution(3440,1440) && plan.modes.count == 6,
               "remember additional custom size")
        plan.choose(.standard)
        verify(!plan.custom && plan.customSize == Resolution(3440,1440) && plan.modes.contains(Resolution(3440,1440)),
               "keep custom size while switching to a preset")
        plan.choose(plan.customSize!)
        verify(plan.custom && plan.size == Resolution(3440,1440), "restore remembered custom size")
        let backend = FakeDisplay()
        let suite = "local.virtualhidpi.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let controller = DisplayController(backend: backend, defaults: defaults)
        verify(!controller.running && controller.keepHiDPI && !controller.login, "safe defaults")
        controller.draft = plan
        verify(DisplayController(backend: FakeDisplay(),defaults: defaults).draft == plan, "load stored draft")
        controller.draft.size = .standard
        let original = controller.draft
        await controller.apply()
        verify(controller.running && !controller.busy && !controller.dirty, "starts")
        verify(controller.live?.pixels == Resolution(3840,2160), "2x backing")
        controller.draft.refreshRate = .hz120
        verify(controller.dirty && controller.live?.rate == 60, "rate change remains pending until applied")
        backend.failures = 1
        await controller.apply()
        verify(!controller.dirty && controller.running && controller.live?.rate == 60 &&
               controller.notice != nil && backend.stops == 0, "failed 120 Hz change keeps 60 Hz display connected")
        await controller.apply()
        controller.draft.refreshRate = .hz120
        await controller.apply()
        verify(controller.live == hz120 && !controller.dirty, "enable high refresh without a size change")
        backend.reading = LiveMode(size: .standard, pixels: Resolution.standard.pixels, rate: 120, mirrored: true)
        controller.check()
        verify(controller.systemMirroring && controller.live?.rate == 120 && !controller.dirty,
               "macOS-restored mirror group leaves the 120 Hz plan intact")
        backend.reading = hz120
        controller.check()
        verify(!controller.systemMirroring, "follow removal of system mirror")
        verify(DisplayController(backend: FakeDisplay(), defaults: defaults).draft.refreshRate == .hz120,
               "save 120 Hz preference")
        backend.reading = LiveMode(size: .standard, pixels: .standard, rate: 60)
        controller.check()
        verify(controller.live == hz120 && backend.repairs == 1, "recover high refresh after low-resolution switch")
        backend.reading = LiveMode(size: .standard, pixels: Resolution.standard.pixels, rate: 60)
        controller.check()
        verify(controller.applied == original && controller.draft == original && !controller.dirty,
               "synchronize an external refresh change")
        var customFast = plan
        customFast.refreshRate = .hz120
        controller.draft = customFast
        await controller.apply()
        verify(controller.live?.rate == 120 && controller.live?.size == customFast.size, "custom size at 120 Hz")
        controller.draft = original
        await controller.apply()
        let startsBeforeFailure = backend.starts
        let repairsBeforeChange = backend.repairs
        controller.draft.size = Resolution(2560,1440)
        verify(controller.dirty && controller.applied == original, "edit without live switching")
        verify(DisplayController(backend: FakeDisplay(),defaults: defaults).draft == original, "unsaved changes not persisted")
        backend.failures = 1
        await controller.apply()
        verify(controller.running && !controller.dirty && controller.draft == original &&
               controller.notice != nil && backend.starts == startsBeforeFailure+2, "fallback after failed change")
        controller.draft = plan
        await controller.apply()
        verify(controller.applied == plan && controller.live?.pixels == plan.size.pixels, "apply custom")
        var mode = LiveMode(size: .standard, pixels: .standard, rate: 60)
        backend.reading = mode
        controller.keepHiDPI = false
        controller.check()
        verify(controller.live?.hidpi == false && backend.repairs == repairsBeforeChange, "allow 1× when protection is off")
        verify(controller.draft.size == .standard, "display the current 1x logical resolution")
        controller.keepHiDPI = true
        verify(controller.live?.hidpi == true && backend.repairs == repairsBeforeChange+1, "recover HiDPI")
        verify(controller.draft.size == .standard && !controller.dirty, "sync changed mode")
        controller.draft = plan
        mode.size = Resolution(1280,720)
        mode.pixels = mode.size.pixels
        backend.reading = mode
        controller.check()
        verify(controller.dirty && controller.draft == plan && controller.applied?.size == mode.size, "preserve edits")
        controller.stop()
        verify(!controller.running && controller.live == nil && backend.reading == nil, "stop")
        backend.failures = 1
        await controller.apply()
        verify(!controller.running && controller.notice != nil && !controller.busy, "startup error")
        await controller.apply()
        controller.draft = original
        backend.failures = 2
        await controller.apply()
        verify(!controller.running && !controller.busy && controller.notice != nil && backend.reading == nil,
               "both a change and the rollback fail safely")
        await controller.apply()
        backend.didEnd?()
        verify(!controller.running && controller.notice != nil && controller.live == nil, "unexpected termination")
        verify(VirtualDisplay.available, "Virtual display classes available on this host")
        print("PASS — \(count) checks. No displays created.")
    }
}

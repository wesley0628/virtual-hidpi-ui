import Foundation

/// Dimensions in logical points. A virtual mode has a 2 × 2 block of pixels per point.
struct Resolution: Codable, Equatable, Hashable {
    let width: Int
    let height: Int

    init(_ width: Int, _ height: Int) {
        self.width = width
        self.height = height
    }

    static let standard = Resolution(1920, 1080)
    var portrait: Bool { height > width }
    var flipped: Resolution { Resolution(height, width) }
    var text: String { "\(width) × \(height)" }
    var pixels: Resolution { Resolution(width * 2, height * 2) }

    // There is no preset-only restriction. Reject unrepresentable dimensions and a
    // single uncompressed 32-bit backing buffer larger than the machine's RAM.
    func problem(memory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> String? {
        guard width > 0, height > 0 else { return "宽和高都需要是正整数。" }
        let limit = Int(UInt32.max) / 2
        guard width <= limit, height <= limit else { return "2× 像素尺寸超出了系统接口的范围。" }
        guard UInt64(width) <= memory / 16 / UInt64(height) else {
            return "单帧图像已超过本机内存，请减小分辨率。"
        }
        return nil
    }

    static func parse(_ width: String, _ height: String) -> Resolution? {
        let values = [width, height].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard values.allSatisfy({ $0.allSatisfy(\.isNumber) }),
              let w = Int(values[0]), let h = Int(values[1]) else { return nil }
        return Resolution(w,h)
    }
}

struct ResolutionPreset: Equatable, Hashable {
    let size: Resolution
    let title: String?

    init(_ width: Int, _ height: Int, title: String? = nil) {
        self.size = Resolution(width, height)
        self.title = title
    }

    init(size: Resolution, title: String? = nil) {
        self.size = size
        self.title = title
    }

    var flipped: ResolutionPreset { ResolutionPreset(size: size.flipped, title: title) }
}

struct SavedResolution: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var name: String
    var size: Resolution

    init(id: UUID = UUID(), name: String = "", size: Resolution) {
        self.id = id
        self.name = Self.normalizeName(name)
        self.size = size
    }

    static func normalizeName(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var displayName: String? { name.isEmpty ? nil : name }

    var menuTitle: String {
        if let displayName { return "\(size.text)  ·  \(displayName)" }
        return size.text
    }
}

enum Aspect: String, CaseIterable, Codable {
    case wide = "16:9", laptop = "16:10", photo = "3:2", classic = "4:3", cinema = "21:9", macbook = "MacBook"

    static let standardCases: [Aspect] = [.wide, .laptop, .photo, .classic, .cinema]

    var presets: [ResolutionPreset] {
        switch self {
        case .wide:
            return [.init(1280, 720), .init(1440, 810), .init(1680, 945), .init(1920, 1080), .init(2560, 1440)]
        case .laptop:
            return [.init(1280, 800), .init(1440, 900), .init(1680, 1050), .init(1920, 1200), .init(2560, 1600)]
        case .photo:
            return [.init(1200, 800), .init(1440, 960), .init(1620, 1080), .init(1920, 1280), .init(2160, 1440)]
        case .classic:
            return [.init(1024, 768), .init(1280, 960), .init(1440, 1080), .init(1600, 1200), .init(2048, 1536)]
        case .cinema:
            return [.init(1680, 720), .init(2100, 900), .init(2520, 1080), .init(2940, 1260), .init(3360, 1440)]
        case .macbook:
            // Half of each Liquid Retina panel's native pixel resolution so 2× HiDPI renders 1:1.
            return [
                .init(1280, 832, title: "MacBook Air 13\""),
                .init(1440, 932, title: "MacBook Air 15\""),
                .init(1512, 982, title: "MacBook Pro 14\""),
                .init(1728, 1117, title: "MacBook Pro 16\"")
            ]
        }
    }

    var sizes: [Resolution] { presets.map(\.size) }
    var isRatio: Bool { rawValue.contains(":") }
    var defaultIndex: Int { self == .macbook ? 2 : 3 }

    func label(portrait: Bool) -> String {
        guard isRatio else { return portrait ? "\(rawValue) 竖屏" : rawValue }
        return portrait ? rawValue.split(separator: ":").reversed().joined(separator: ":") : rawValue
    }

    static func matching(_ resolution: Resolution) -> Aspect? {
        let landscape = resolution.portrait ? resolution.flipped : resolution
        return allCases.first { $0.sizes.contains(landscape) }
    }

    static func presetTitle(for resolution: Resolution) -> String? {
        let landscape = resolution.portrait ? resolution.flipped : resolution
        for group in allCases {
            if let preset = group.presets.first(where: { $0.size == landscape }) {
                return preset.title
            }
        }
        return nil
    }
}

enum DisplayRole: String, Codable, CaseIterable {
    case extend = "扩展显示器"
    case mirror = "镜像到主屏幕"
}

enum RefreshRate: Int, Codable, CaseIterable {
    case hz60 = 60, hz120 = 120
    var hertz: Double { Double(rawValue) }
    var label: String { "\(rawValue) Hz" }
    // Accept NTSC-like timings such as 59.94 and 119.88, never an unknown (zero) rate.
    func matches(_ observed: Double) -> Bool { abs(hertz - observed) < 0.5 }
}

struct DisplayPlan: Equatable, Codable {
    var size: Resolution = .standard
    var role: DisplayRole = .extend
    var aspect: Aspect = .wide
    var refreshRate: RefreshRate = .hz60
    // Remember the last custom size while the user explores presets.
    var customSize: Resolution?
    var presetChoices: [ResolutionPreset] { size.portrait ? aspect.presets.map(\.flipped) : aspect.presets }
    var choices: [Resolution] { size.portrait ? aspect.sizes.map(\.flipped) : aspect.sizes }
    var modes: [Resolution] {
        var result = [size] + choices.filter { $0 != size }
        if let customSize, !result.contains(customSize) { result.append(customSize) }
        return result
    }
    var custom: Bool { !choices.contains(size) }

    mutating func choose(_ resolution: Resolution) {
        size = resolution
        if let matching = Aspect.matching(resolution) {
            aspect = matching
        }
        if custom { customSize = resolution }
    }

    mutating func rotate() {
        size = size.flipped
        if custom { customSize = size }
    }

    mutating func setAspect(_ value: Aspect) {
        let currentIndex = choices.firstIndex(of: size)
        aspect = value
        let target = choices
        let index = currentIndex.map { min($0, target.count - 1) } ?? min(value.defaultIndex, target.count - 1)
        size = target[index]
    }
}

extension DisplayPlan {
    // Keep the user's saved size, aspect and display role when upgrading from 1.0.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        size = try values.decode(Resolution.self, forKey: .size)
        role = try values.decode(DisplayRole.self, forKey: .role)
        aspect = (try? values.decode(Aspect.self, forKey: .aspect)) ?? Aspect.matching(size) ?? .wide
        refreshRate = try values.decodeIfPresent(RefreshRate.self, forKey: .refreshRate) ?? .hz60
        customSize = try values.decodeIfPresent(Resolution.self, forKey: .customSize)
        if customSize?.problem() != nil { customSize = nil }
        if !choices.contains(size), let matched = Aspect.matching(size) {
            aspect = matched
            if customSize == size { customSize = nil }
        }
        // Migrate a 1.1 configuration whose active size was custom before the
        // dedicated remembered-size field existed.
        if customSize == nil && !choices.contains(size) { customSize = size }
    }
}

struct LiveMode: Equatable {
    var size: Resolution
    var pixels: Resolution
    var rate: Double
    var mirrored: Bool = false
    var hidpi: Bool { size.pixels == pixels }
    var rateText: String {
        guard rate.isFinite, rate > 0 else { return "刷新率未知" }
        return rate.formatted(.number.precision(.fractionLength(0...2))) + " Hz"
    }
    var nominalRate: RefreshRate? { RefreshRate.allCases.first { $0.matches(rate) } }
    func matches(size target: Resolution, rate expected: RefreshRate) -> Bool {
        size == target && hidpi && expected.matches(rate)
    }
}

struct DisplayFailure: LocalizedError {
    let message: String
    init(_ text: String) { message = text }
    var errorDescription: String? { message }
}

@MainActor
protocol DisplayBackend: AnyObject {
    var didEnd: (() -> Void)? { get set }
    func start(_ plan: DisplayPlan) async throws -> LiveMode
    func stop()
    func inspect(repair: Bool) throws -> LiveMode
}

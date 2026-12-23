import AppKit
import ServiceManagement
import SwiftUI

struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    var loginSettings = false
}

@MainActor
final class DisplayController: ObservableObject {
    @Published var draft: DisplayPlan {
        didSet { if !busy && applied == nil { save(draft) } }
    }
    @Published private(set) var savedResolutions: [SavedResolution]
    @Published private(set) var applied: DisplayPlan?
    @Published private(set) var live: LiveMode?
    @Published private(set) var busy = false
    @Published private(set) var login = false
    @Published var keepHiDPI: Bool {
        didSet {
            defaults?.set(keepHiDPI, forKey: "keepHiDPI")
            if keepHiDPI { check() }
        }
    }
    @Published var notice: Notice?
    @Published private(set) var warning: String?
    var stateChanged: (() -> Void)?
    private static let savedResolutionsKey = "savedResolutions"
    private let backend: DisplayBackend
    private let defaults: UserDefaults?
    private var changeTask: Task<Void, Never>?
    private var pendingCheck: Task<Void, Never>?
    private var timer: Timer?

    var running: Bool { applied != nil }
    var dirty: Bool { running && applied != draft }
    var systemMirroring: Bool { live?.mirrored == true && applied?.role == .extend }
    var status: String {
        if busy { return running ? "正在应用" : "正在开启" }
        if warning != nil { return "需检查" }
        if live?.hidpi == false { return "运行中 · 1×" }
        if systemMirroring { return "运行中 · 系统镜像" }
        return running ? "运行中" : "未开启"
    }

    init(backend: DisplayBackend, defaults: UserDefaults? = .standard) {
        self.backend = backend
        self.defaults = defaults
        let loadedDraft: DisplayPlan
        if let data = defaults?.data(forKey: "configuration"),
           let config = try? JSONDecoder().decode(DisplayPlan.self, from: data), config.size.problem() == nil {
            loadedDraft = config
        } else {
            loadedDraft = DisplayPlan()
        }
        draft = loadedDraft
        var migratedSaved = false
        if let data = defaults?.data(forKey: Self.savedResolutionsKey),
           let decoded = try? JSONDecoder().decode([SavedResolution].self, from: data) {
            var seen = Set<Resolution>()
            savedResolutions = decoded.compactMap { entry in
                guard entry.size.problem() == nil, seen.insert(entry.size).inserted else { return nil }
                return SavedResolution(id: entry.id, name: entry.name, size: entry.size)
            }
        } else if let legacyCustom = loadedDraft.customSize,
                  legacyCustom.problem() == nil,
                  Aspect.matching(legacyCustom) == nil {
            // Migrate the remembered 1.2 custom resolution into the saved custom list.
            savedResolutions = [SavedResolution(size: legacyCustom)]
            migratedSaved = true
        } else {
            savedResolutions = []
        }
        keepHiDPI = defaults?.object(forKey: "keepHiDPI") as? Bool ?? true
        if migratedSaved { saveSavedResolutions() }
        backend.didEnd = { [weak self] in self?.unexpectedStop() }
    }

    private func save(_ config: DisplayPlan) {
        if let data = try? JSONEncoder().encode(config) { defaults?.set(data, forKey: "configuration") }
    }

    private func saveSavedResolutions() {
        if let data = try? JSONEncoder().encode(savedResolutions) {
            defaults?.set(data, forKey: Self.savedResolutionsKey)
        }
    }

    func savedResolution(for size: Resolution) -> SavedResolution? {
        savedResolutions.first { $0.size == size }
    }

    @discardableResult
    func saveCustomResolution(_ size: Resolution, name: String = "", editing id: UUID? = nil) -> SavedResolution? {
        guard size.problem() == nil else { return nil }
        let cleanName = SavedResolution.normalizeName(name)
        let saved: SavedResolution
        if let id, let index = savedResolutions.firstIndex(where: { $0.id == id }) {
            let previousSize = savedResolutions[index].size
            savedResolutions[index].size = size
            savedResolutions[index].name = cleanName
            savedResolutions.removeAll { $0.id != id && $0.size == size }
            saved = savedResolutions.first(where: { $0.id == id }) ?? SavedResolution(id: id, name: cleanName, size: size)
            if draft.size == previousSize && previousSize != size {
                draft.choose(size)
            }
        } else if let existingIndex = savedResolutions.firstIndex(where: { $0.size == size }) {
            if !cleanName.isEmpty {
                savedResolutions[existingIndex].name = cleanName
            }
            saved = savedResolutions[existingIndex]
        } else {
            let entry = SavedResolution(name: cleanName, size: size)
            savedResolutions.append(entry)
            saved = entry
        }
        saveSavedResolutions()
        stateChanged?()
        return saved
    }

    func deleteCustomResolution(_ id: UUID) {
        guard let index = savedResolutions.firstIndex(where: { $0.id == id }) else { return }
        let removed = savedResolutions.remove(at: index)
        saveSavedResolutions()
        let fallback = savedResolutions.last?.size
        if var current = applied, current.customSize == removed.size && current.size != removed.size {
            current.customSize = fallback
            applied = current
            save(current)
        }
        if draft.customSize == removed.size && draft.size != removed.size {
            draft.customSize = fallback
        }
        stateChanged?()
    }

    func refreshLogin() {
        login = SMAppService.mainApp.status == .enabled
    }

    func changeLogin(_ value: Bool) {
        defer { refreshLogin() }
        do {
            let service = SMAppService.mainApp
            if value {
                if service.status != .requiresApproval { try service.register() }
                if service.status == .requiresApproval {
                    notice = Notice(title: "登录项需要批准", detail: "请在系统设置的「登录项」中允许 Virtual HiDPI。", loginSettings: true)
                }
            } else {
                try service.unregister()
            }
        } catch {
            notice = Notice(title: "无法更新登录项", detail: "请确认本应用放在「应用程序」文件夹中，并检查系统设置中的登录项。\n\(error.localizedDescription)", loginSettings: true)
        }
    }

    func begin() {
        guard !busy else { return }
        changeTask = Task { await apply() }
    }

    func apply() async {
        guard !busy else { return }
        let desired = draft
        if let issue = desired.size.problem() {
            notice = Notice(title: "分辨率无效", detail: issue)
            return
        }
        let previous = applied
        busy = true
        warning = nil
        notice = nil
        cancelMonitoring()
        stateChanged?()
        defer {
            busy = false
            if running { startMonitoring() }
            stateChanged?()
        }
        do {
            live = try await backend.start(desired)
            applied = desired
            save(desired)
        } catch {
            guard !Task.isCancelled else { return }
            let reason = error.localizedDescription
            if let previous {
                do {
                    // If a timing was refused, the existing display may still be usable.
                    // Try the old settings before disconnecting it.
                    live = try await backend.start(previous)
                    applied = previous
                    draft = previous
                    notice = Notice(title: "已恢复上次配置", detail: reason)
                } catch {
                    backend.stop()
                    applied = nil
                    live = nil
                    notice = Notice(title: "无法恢复虚拟显示器", detail: reason + "\n" + error.localizedDescription)
                }
            } else {
                backend.stop()
                live = nil
                notice = Notice(title: "无法开启虚拟显示器", detail: reason)
            }
        }
    }

    func stop() {
        cancelMonitoring()
        changeTask?.cancel()
        backend.stop()
        applied = nil
        live = nil
        warning = nil
        stateChanged?()
    }

    private func unexpectedStop() {
        guard running && !busy else { return }
        notice = Notice(title: "虚拟显示器已断开", detail: "macOS 结束了本次显示会话。你可以重新开启虚拟显示器。")
        stop()
    }

    private func startMonitoring() {
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check() }
        }
        scheduleCheck()
    }

    private func cancelMonitoring() {
        timer?.invalidate()
        timer = nil
        pendingCheck?.cancel()
        pendingCheck = nil
    }

    func scheduleCheck() {
        guard running && !busy else { return }
        pendingCheck?.cancel()
        pendingCheck = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 950_000_000) } catch { return }
            self?.check()
        }
    }

    func check() {
        guard var active = applied, !busy else { return }
        do {
            let reading = try backend.inspect(repair: keepHiDPI)
            warning = nil
            if live != reading {
                let hasEdits = dirty
                live = reading
                if reading.size != active.size && reading.size.problem() == nil {
                    active.choose(reading.size)
                }
                if reading.hidpi, let rate = reading.nominalRate { active.refreshRate = rate }
                applied = active
                if !hasEdits { draft = active }
                if reading.hidpi && active.size == reading.size { save(active) }
                stateChanged?()
            }
        } catch {
            warning = error.localizedDescription
            stateChanged?()
        }
    }
}

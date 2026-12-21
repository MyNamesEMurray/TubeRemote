import SwiftUI

enum GlowSource: String { case page, frames }

final class AppSettings: ObservableObject {
    @Published var deviceName: String {
        didSet { UserDefaults.standard.set(deviceName, forKey: "deviceName") }
    }
    @Published var defaultMode: Mode {
        didSet { UserDefaults.standard.set(defaultMode.rawValue, forKey: "defaultMode") }
    }
    @Published var preferredQuality: String {
        didSet {
            UserDefaults.standard.set(preferredQuality, forKey: "preferredQuality")
            Log.add("setting preferredQuality = \(preferredQuality)")
        }
    }
    @Published var savedQueue: SavedQueue {
        didSet { Store.write("queue.json", try? JSONEncoder().encode(savedQueue)) }
    }
    @Published var autoplay: Bool {
        didSet {
            UserDefaults.standard.set(autoplay, forKey: "autoplay")
            Log.add("setting autoplay = \(autoplay)")
        }
    }
    @Published var skipSeconds: Int {
        didSet {
            UserDefaults.standard.set(skipSeconds, forKey: "skipSeconds")
            Log.add("setting skipSeconds = \(skipSeconds)")
        }
    }
    @Published var captionLanguage: String {
        didSet {
            UserDefaults.standard.set(captionLanguage, forKey: "captionLanguage")
            Log.add("setting captionLanguage = \(captionLanguage.isEmpty ? "device" : captionLanguage)")
        }
    }
    @Published var hideStatusBar: Bool {
        didSet {
            UserDefaults.standard.set(hideStatusBar, forKey: "hideStatusBar")
            Log.add("setting hideStatusBar = \(hideStatusBar)")
        }
    }
    @Published var ambientGlow: Bool {
        didSet {
            UserDefaults.standard.set(ambientGlow, forKey: "ambientGlow")
            Log.add("setting ambientGlow = \(ambientGlow)")
        }
    }
    @Published var glowSource: GlowSource {
        didSet {
            UserDefaults.standard.set(glowSource.rawValue, forKey: "glowSource")
            Log.add("setting glowSource = \(glowSource.rawValue)")
        }
    }
    @Published var lockScreenControls: Bool {
        didSet {
            UserDefaults.standard.set(lockScreenControls, forKey: "lockScreenControls")
            Log.add("setting lockScreenControls = \(lockScreenControls)")
        }
    }
    @Published var haptics: Bool {
        didSet {
            UserDefaults.standard.set(haptics, forKey: "haptics")
            Log.add("setting haptics = \(haptics)")
        }
    }
    @Published var hasOnboarded: Bool {
        didSet { UserDefaults.standard.set(hasOnboarded, forKey: "hasOnboarded") }
    }
    @Published var paired: [PairedDevice] {
        didSet { Store.write("paired.json", try? JSONEncoder().encode(paired), backup: false) }
    }
    let deviceKey: String

    func paired(_ key: String) -> PairedDevice? { paired.first { $0.key == key } }

    func addPaired(_ d: PairedDevice) {
        paired.removeAll { $0.key == d.key }
        paired.append(d)
    }

    var lastViewerKey: String? {
        get { UserDefaults.standard.string(forKey: "lastViewer") }
        set { UserDefaults.standard.set(newValue, forKey: "lastViewer") }
    }

    var name: String {
        let t = deviceName.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? UIDevice.current.model : t
    }

    init() {
        let d = UserDefaults.standard
        deviceName = d.string(forKey: "deviceName") ?? UIDevice.current.name
        defaultMode = Mode(rawValue: d.string(forKey: "defaultMode") ?? "") ?? .remote
        preferredQuality = d.string(forKey: "preferredQuality") ?? "auto"
        let stored = Store.read("queue.json")
        savedQueue = stored.flatMap { try? JSONDecoder().decode(SavedQueue.self, from: $0) }
            ?? SavedQueue(queue: stored.flatMap { try? JSONDecoder().decode([VideoItem].self, from: $0) } ?? [])
        autoplay = d.bool(forKey: "autoplay")
        haptics = d.object(forKey: "haptics") as? Bool ?? true
        lockScreenControls = d.bool(forKey: "lockScreenControls")
        hideStatusBar = d.bool(forKey: "hideStatusBar")
        ambientGlow = d.bool(forKey: "ambientGlow")
        glowSource = d.string(forKey: "glowSource").flatMap { GlowSource(rawValue: $0) } ?? .frames
        skipSeconds = min(max(d.object(forKey: "skipSeconds") as? Int ?? 10, 5), 30)
        captionLanguage = d.string(forKey: "captionLanguage") ?? ""
        hasOnboarded = d.bool(forKey: "hasOnboarded")
        paired = Store.read("paired.json").flatMap { try? JSONDecoder().decode([PairedDevice].self, from: $0) } ?? []
        if let k = d.string(forKey: "deviceKey") {
            deviceKey = k
        } else {
            let k = String(UUID().uuidString.prefix(8))
            d.set(k, forKey: "deviceKey")
            deviceKey = k
        }
    }
}

extension AppSettings {
    func mirrorForShare(pro: Bool) {
        let ok = SharedConfig(deviceKey: deviceKey, deviceName: name, paired: paired, lastViewer: lastViewerKey,
                              pro: pro).write()
        if !ok { Log.add(SharedConfig.available ? "share: could not write the shared file" : "share: App Group not available to this build") }
    }
}

/// Small files in Application Support, readable after first unlock so a locked viewer can still authenticate.
enum Store {
    private static func url(_ name: String) -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    static func read(_ name: String) -> Data? { try? Data(contentsOf: url(name)) }

    static func write(_ name: String, _ data: Data?, backup: Bool = true) {
        guard let data else { return }
        var u = url(name)
        try? data.write(to: u, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        if !backup {
            var v = URLResourceValues()
            v.isExcludedFromBackup = true
            try? u.setResourceValues(v)
        }
    }
}

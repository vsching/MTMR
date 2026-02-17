import Foundation

class PresetManager {
    static let shared = PresetManager()

    private let preset1Path = appSupportDirectory.appending("/items.json")
    private let preset2Path = appSupportDirectory.appending("/items2.json")

    var currentPreset: Int {
        get { UserDefaults.standard.integer(forKey: "currentPreset").clamped(to: 1...2) }
        set { UserDefaults.standard.set(newValue, forKey: "currentPreset") }
    }

    func toggle() {
        if currentPreset == 1 {
            currentPreset = 2
            ensurePreset2Exists()
            TouchBarController.shared.reloadPreset(path: preset2Path)
        } else {
            currentPreset = 1
            TouchBarController.shared.reloadPreset(path: preset1Path)
        }
    }

    func loadCurrent() {
        if currentPreset == 2 && FileManager.default.fileExists(atPath: preset2Path) {
            TouchBarController.shared.reloadPreset(path: preset2Path)
        }
    }

    private func ensurePreset2Exists() {
        if !FileManager.default.fileExists(atPath: preset2Path) {
            try? FileManager.default.copyItem(atPath: preset1Path, toPath: preset2Path)
        }
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        return Swift.max(range.lowerBound, Swift.min(range.upperBound, self))
    }
}

import Foundation

// Tokens and keys live in a small local JSON file instead of the Keychain:
// the app is ad-hoc signed, so Keychain showed an authorization prompt on
// every rebuild, which froze the main thread and hid the menu bar icon.
// The file is chmod 600, which is fine for a personal utility.
enum Secrets {

    private static var cache: [String: String] = [:]

    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("HealthBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("secrets.json")
    }

    private static func load() -> [String: String] {
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            return [:]
        }
        return json
    }

    static func read(_ key: String) -> String? {
        if let v = cache[key] { return v }
        let value = load()[key]
        cache = load()
        return value
    }

    static func write(_ key: String, _ value: String) {
        var json = load()
        json[key] = value
        persist(json)
        cache = json
    }

    static func delete(_ key: String) {
        var json = load()
        json.removeValue(forKey: key)
        persist(json)
        cache = json
    }

    private static func persist(_ json: [String: String]) {
        guard let data = try? JSONSerialization.data(withJSONObject: json) else { return }
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
import Foundation

/// Firefox sends the add-on ID to the native host, but uses a per-profile UUID in its web areas.
public enum FirefoxExtension {
    public static let browserID = "org.mozilla.firefox"
    public static let browserTeamID = "43AQ936H96"
    public static let primaryID = "password-manager-firefox-extension@apple.com"
    public static let officialIDs: Set<String> = [primaryID, "apple-passwords-firefox-extension@apple.com"]
    public static let nativeManifest = "/Library/Application Support/Mozilla/NativeMessagingHosts/com.apple.passwordmanager.json"

    public static func helperID(arguments: [String]) -> String? {
        guard arguments.count == 3, arguments[1] == nativeManifest, officialIDs.contains(arguments[2]) else { return nil }
        return arguments[2]
    }

    public static func defaultProfile(in profileINI: String) -> String? {
        var isInstall = false
        var paths = Set<String>()
        for line in profileINI.components(separatedBy: .newlines) {
            if line.hasPrefix("[") { isInstall = line.hasPrefix("[Install") }
            else if isInstall, line.hasPrefix("Default=") { paths.insert(String(line.dropFirst(8))) }
        }
        guard paths.count == 1, let path = paths.first, path.hasPrefix("Profiles/"),
              !path.dropFirst("Profiles/".count).isEmpty,
              path.split(separator: "/", omittingEmptySubsequences: false).count == 2,
              !path.hasSuffix("/."), !path.hasSuffix("/..") else { return nil }
        return path
    }

    /// Require Firefox's signed, active profile add-on record as well as its UUID preference.
    public static func popupHosts(prefs: String, extensions: Data) -> [String: String] {
        let prefix = #"user_pref("extensions.webextensions.uuids", "#
        let entries = prefs.components(separatedBy: .newlines).filter { $0.hasPrefix(prefix) }
        guard entries.count == 1, let line = entries.first, line.hasSuffix(");"),
              let jsonString = try? JSONDecoder().decode(String.self, from: Data(line.dropFirst(prefix.count).dropLast(2).utf8)),
              let uuids = try? JSONDecoder().decode([String: String].self, from: Data(jsonString.utf8)),
              let registry = try? JSONDecoder().decode(Registry.self, from: extensions) else { return [:] }
        var hosts: [String: String] = [:]
        for id in officialIDs {
            let records = registry.addons.filter { $0.id == id }
            guard records.count == 1, let record = records.first, record.active == true,
                  record.location == "app-profile", record.signedState == 2,
                  let uuid = uuids[id], let host = UUID(uuidString: uuid)?.uuidString.lowercased(),
                  uuids.values.filter({ $0.lowercased() == host }).count == 1 else { continue }
            hosts[id] = host
        }
        return hosts
    }

    private struct Registry: Decodable {
        struct Addon: Decodable {
            let id: String
            let active: Bool?
            let location: String?
            let signedState: Int?
        }
        let addons: [Addon]
    }
}

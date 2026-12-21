import Foundation
import WebKit

/// A RuneLite Web server the player has added, e.g. https://pc.tailnet.ts.net/
/// or https://play.example.com/sam/.
struct Server: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var url: URL

    /// The web origin (scheme://host[:port]), as `location.origin` spells it.
    var origin: String { Server.origin(of: url) }

    static func origin(of url: URL) -> String {
        origin(scheme: url.scheme, host: url.host, port: url.port)
    }

    static func origin(of securityOrigin: WKSecurityOrigin) -> String {
        origin(scheme: securityOrigin.protocol, host: securityOrigin.host, port: securityOrigin.port)
    }

    static func origin(scheme: String?, host: String?, port: Int?) -> String {
        let scheme = (scheme ?? "").lowercased()
        var host = (host ?? "").lowercased()
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        if host.contains(":") { host = "[\(host)]" }  // IPv6 literal
        let defaultPort = scheme == "https" ? 443 : scheme == "http" ? 80 : nil
        var origin = "\(scheme)://\(host)"
        if let port, port != 0, port != defaultPort { origin += ":\(port)" }
        return origin
    }

    /// Turns what the player typed into the server's base URL, or nil if it
    /// isn't a usable http(s) address. Without a scheme, LAN addresses get
    /// http:// and everything else https://.
    static func normalizedURL(from text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        let hadScheme = text.contains("://")
        if !hadScheme { text = "https://" + text }
        guard var parts = URLComponents(string: text),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty
        else { return nil }
        parts.scheme = hadScheme ? scheme : (isLocal(host) ? "http" : "https")
        parts.query = nil
        parts.fragment = nil
        // The page loads everything relative to its own folder, so the base
        // path must end in a slash (play.example.com/sam -> /sam/).
        if !parts.path.hasSuffix("/") { parts.path += "/" }
        return parts.url
    }

    private static func isLocal(_ host: String) -> Bool {
        let host = host.lowercased()
        if host.hasSuffix(".local") || !host.contains(".") { return true }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4, host.split(separator: ".").count == 4 else { return false }
        switch (octets[0], octets[1]) {
        case (10, _), (127, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        default: return false
        }
    }
}

/// The saved server list, kept in UserDefaults (it holds no secrets).
@MainActor
final class ServerStore: ObservableObject {
    @Published private(set) var servers: [Server] = []

    private let defaults: UserDefaults
    private static let serversKey = "servers"
    private static let autoOpenKey = "autoOpenServer"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.serversKey),
           let saved = try? JSONDecoder().decode([Server].self, from: data) {
            servers = saved
        }
    }

    /// The server that was open when the app was last closed.
    var autoOpenServer: Server? {
        get {
            guard let id = defaults.string(forKey: Self.autoOpenKey) else { return nil }
            return servers.first { $0.id.uuidString == id }
        }
        set { defaults.set(newValue?.id.uuidString, forKey: Self.autoOpenKey) }
    }

    func save(_ server: Server) {
        if let index = servers.firstIndex(where: { $0.id == server.id }) {
            let old = servers[index]
            servers[index] = server
            forgetLoginIfUnused(origin: old.origin)
        } else {
            servers.append(server)
        }
        persist()
    }

    func remove(_ server: Server) {
        servers.removeAll { $0.id == server.id }
        forgetLoginIfUnused(origin: server.origin)
        persist()
    }

    /// Deletes Keychain data for an origin that no saved server uses any more.
    private func forgetLoginIfUnused(origin: String) {
        guard !servers.contains(where: { $0.origin == origin }) else { return }
        KeychainStore.removeAll(origin: origin)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(servers) {
            defaults.set(data, forKey: Self.serversKey)
        }
    }
}

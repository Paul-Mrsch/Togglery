import Foundation
import Network

/// The address of a Home Assistant server, as typed by the user.
public struct HomeAssistantAddress: Equatable, Sendable {
    /// Scheme, host and port only, such as `http://homeassistant.local:8123`.
    public let url: URL
    private let host: String

    /// Accepts an address copied from the browser, or without its scheme. Nil when it has no valid host.
    public init?(_ text: String) {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasScheme = text.contains("://")
        if !hasScheme { text = "http://" + text }
        guard let typed = URLComponents(string: text), let host = typed.host, !host.isEmpty,
              !host.contains(where: \.isWhitespace) else { return nil }
        self.host = host.trimmingCharacters(in: ["[", "]"]).lowercased()
        var parts = URLComponents()
        switch typed.scheme?.lowercased() {
        // Without a scheme, plain HTTP is only assumed at home.
        case "http" where !hasScheme && !Self.isLocal(self.host): parts.scheme = "https"
        case "http", "ws": parts.scheme = "http"
        case "https", "wss": parts.scheme = "https"
        default: return nil
        }
        parts.host = host.lowercased()
        parts.port = typed.port
        guard let url = parts.url else { return nil }
        self.url = url
    }

    var webSocketURL: URL {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        parts.scheme = parts.scheme == "https" ? "wss" : "ws"
        parts.path = "/api/websocket"
        return parts.url!
    }

    /// Whether the token would cross the internet without encryption.
    public var isExposed: Bool { url.scheme == "http" && !Self.isLocal(host) }

    private static func isLocal(_ host: String) -> Bool {
        if let address = IPv4Address(host) {
            let bytes = [UInt8](address.rawValue)
            return switch (bytes[0], bytes[1]) {
            case (10, _), (127, _), (192, 168), (169, 254): true
            case (172, 16...31): true
            // Private networks such as Tailscale, already encrypted.
            case (100, 64...127): true
            default: false
            }
        }
        if let address = IPv6Address(host) {
            let bytes = [UInt8](address.rawValue)
            return address.isLoopback || address.isLinkLocal || bytes[0] & 0xFE == 0xFC
        }
        return !host.contains(".") || [".local", ".lan", ".home", ".internal", ".home.arpa"].contains(where: host.hasSuffix)
    }
}

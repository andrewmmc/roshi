import Foundation

public let proxySettingKey = "network-proxy"

public struct ProxyConfig: Codable, Sendable, Hashable {
    public var httpProxy: String
    public var httpsProxy: String
    public var noProxy: String

    public init(httpProxy: String = "", httpsProxy: String = "", noProxy: String = "") {
        self.httpProxy = httpProxy
        self.httpsProxy = httpsProxy
        self.noProxy = noProxy
    }

    public static func normalize(_ value: ProxyConfig?) -> ProxyConfig {
        ProxyConfig(
            httpProxy: value?.httpProxy.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            httpsProxy: value?.httpsProxy.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            noProxy: value?.noProxy.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
    }

    /// CFNetwork proxy dictionary. An empty config leaves the system proxy settings in place.
    public func sessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        guard let dictionary = proxyDictionary() else { return configuration }
        configuration.connectionProxyDictionary = dictionary
        return configuration
    }

    /// Session that sends proxy credentials from the configured proxy URLs.
    public func makeSession() -> URLSession {
        URLSession(configuration: sessionConfiguration(), delegate: ProxyAuthDelegate(proxy: self), delegateQueue: nil)
    }

    public func proxyDictionary() -> [AnyHashable: Any]? {
        var dictionary: [AnyHashable: Any] = [:]
        if let http = Self.endpoint(httpProxy) {
            dictionary[kCFNetworkProxiesHTTPEnable as String] = 1
            dictionary[kCFNetworkProxiesHTTPProxy as String] = http.host
            dictionary[kCFNetworkProxiesHTTPPort as String] = http.port
        }
        let httpsValue = httpsProxy.isEmpty ? httpProxy : httpsProxy
        if let https = Self.endpoint(httpsValue) {
            dictionary[kCFNetworkProxiesHTTPSEnable as String] = 1
            dictionary[kCFNetworkProxiesHTTPSProxy as String] = https.host
            dictionary[kCFNetworkProxiesHTTPSPort as String] = https.port
        }
        guard !dictionary.isEmpty else { return nil }
        let exceptions = noProxy.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter {
            !$0.isEmpty
        }
        if !exceptions.isEmpty { dictionary[kCFNetworkProxiesExceptionsList as String] = exceptions }
        return dictionary
    }

    /// Username and password embedded in the HTTP or HTTPS proxy URL, if the challenge matches that proxy.
    public func credential(forProxyHost host: String, port: Int) -> URLCredential? {
        let endpoints = [Self.endpoint(httpProxy), Self.endpoint(httpsProxy.isEmpty ? httpProxy : httpsProxy)]
        guard
            let match = endpoints.compactMap({ $0 }).first(where: {
                $0.host.caseInsensitiveCompare(host) == .orderedSame && $0.port == port
            }),
            let username = match.username, !username.isEmpty
        else { return nil }
        return URLCredential(user: username, password: match.password ?? "", persistence: .forSession)
    }

    /// Empty values are allowed. Any other value must be an `http` or `https` URL with a host.
    public static func isValidProxyURL(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty
        else { return false }
        return true
    }

    private static func endpoint(_ raw: String) -> (
        host: String, port: Int, username: String?, password: String?
    )? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let withScheme = trimmed.contains("://") ? trimmed : "http://\(trimmed)"
        guard let url = URL(string: withScheme), let host = url.host, !host.isEmpty else { return nil }
        let scheme = url.scheme?.lowercased()
        let port = url.port ?? (scheme == "https" ? 443 : 80)
        return (
            host, port, url.user?.removingPercentEncoding ?? url.user,
            url.password?.removingPercentEncoding ?? url.password
        )
    }
}

/// Answers proxy authentication challenges with credentials from the proxy URL.
final class ProxyAuthDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let proxy: ProxyConfig

    init(proxy: ProxyConfig) {
        self.proxy = proxy
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge
    ) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        guard space.isProxy(), challenge.previousFailureCount == 0,
            let credential = proxy.credential(forProxyHost: space.host, port: space.port)
        else { return (.performDefaultHandling, nil) }
        return (.useCredential, credential)
    }
}

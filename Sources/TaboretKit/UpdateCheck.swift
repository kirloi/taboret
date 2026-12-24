import Foundation

/// Asks GitHub for the latest version. The only place where Taboret goes online.
public enum UpdateCheck {
    public static let page = URL(string: "https://github.com/kirloi/taboret/releases/latest")!

    /// Nil when nothing has been published yet.
    public static func latest() async throws -> String? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/kirloi/taboret/releases/latest")!, timeoutInterval: 20)
        // GitHub wants a name; the default one also tells the macOS version.
        request.setValue("Taboret", forHTTPHeaderField: "User-Agent")
        let session = session()
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 404: return nil
        case 200:
            guard let version = version(in: data) else { throw URLError(.cannotParseResponse) }
            return version
        default: throw URLError(.badServerResponse)
        }
    }

    /// Only digits and dots get through, because the text ends up on screen.
    static func version(in answer: Data) -> String? {
        struct Release: Decodable { let tag_name: String }
        guard let tag = try? JSONDecoder().decode(Release.self, from: answer).tag_name else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return version.wholeMatch(of: #/\d+(\.\d+){1,3}/#) == nil ? nil : version
    }

    public static func isNewer(_ version: String, than current: String) -> Bool {
        version.compare(current, options: .numeric) == .orderedDescending
    }

    /// Nothing about the request is written to disk: no cache, cookies or stored passwords.
    private static func session() -> URLSession {
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCache = nil
        settings.httpCookieStorage = nil
        settings.urlCredentialStorage = nil
        settings.tlsMinimumSupportedProtocolVersion = .TLSv12
        return URLSession(configuration: settings, delegate: NoRedirects(), delegateQueue: nil)
    }
}

/// GitHub answers this question itself. A redirect would only take it somewhere else.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

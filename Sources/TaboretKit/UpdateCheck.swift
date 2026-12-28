import Foundation

/// Asks GitHub for the latest version. The only place where Taboret goes online.
public enum UpdateCheck {
    public static let page = URL(string: "https://github.com/kirloi/taboret/releases/latest")!

    /// Nil when nothing has been published yet.
    public static func latest() async throws -> Release? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/kirloi/taboret/releases/latest")!, timeoutInterval: 20)
        // GitHub wants a name; the default one also tells the macOS version.
        request.setValue("Taboret", forHTTPHeaderField: "User-Agent")
        let session = session()
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 404: return nil
        case 200:
            guard let release = release(in: data) else { throw URLError(.cannotParseResponse) }
            return release
        default: throw URLError(.badServerResponse)
        }
    }

    public struct Release: Sendable {
        public let version: String
        /// The disk image, when the release has one.
        public let image: URL?
        let size: Int
    }

    static func release(in answer: Data) -> Release? {
        struct Answer: Decodable {
            struct Asset: Decodable { let name: String, browser_download_url: String, size: Int }
            let assets: [Asset]?
        }
        guard let version = version(in: answer), let found = try? JSONDecoder().decode(Answer.self, from: answer) else { return nil }
        let file = found.assets?.first {
            $0.name == "Taboret-\(version).dmg" && $0.browser_download_url.hasPrefix("https://github.com/kirloi/taboret/releases/download/")
        }
        return Release(version: version, image: file.flatMap { URL(string: $0.browser_download_url) }, size: file?.size ?? 0)
    }

    /// The disk image, whole, in the temporary folder.
    public static func download(_ release: Release) async throws -> URL {
        guard let address = release.image else { throw URLError(.badURL) }
        var request = URLRequest(url: address, timeoutInterval: 60)
        request.setValue("Taboret", forHTTPHeaderField: "User-Agent")
        // Here GitHub does send elsewhere, to where it keeps the files.
        let session = session(followsRedirects: true)
        defer { session.finishTasksAndInvalidate() }
        let (file, response) = try await session.download(for: request)
        let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard (response as? HTTPURLResponse)?.statusCode == 200, size == release.size else { throw URLError(.badServerResponse) }
        let image = FileManager.default.temporaryDirectory.appending(path: "Taboret-\(UUID().uuidString).dmg")
        try FileManager.default.moveItem(at: file, to: image)
        return image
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
    private static func session(followsRedirects: Bool = false) -> URLSession {
        let settings = URLSessionConfiguration.ephemeral
        settings.urlCache = nil
        settings.httpCookieStorage = nil
        settings.urlCredentialStorage = nil
        settings.tlsMinimumSupportedProtocolVersion = .TLSv12
        return URLSession(configuration: settings, delegate: followsRedirects ? nil : NoRedirects(), delegateQueue: nil)
    }
}

/// GitHub answers this question itself. A redirect would only take it somewhere else.
private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}

import AppKit
import Foundation
import SwiftUI

// MARK: - Appcast XML Models & Parser (Sparkle-Compatible)

public struct AppcastItem: Sendable {
    public let version: String
    public let shortVersion: String
    public let downloadURL: URL?
    public let releaseNotesURL: URL?
    public let edSignature: String?
}

final class AppcastFeedParser: NSObject, XMLParserDelegate {
    private var items: [AppcastItem] = []
    private var currentElement = ""
    private var currentShortVersion = ""
    private var currentVersion = ""
    private var currentEnclosureURL: URL?
    private var currentEdSignature: String?
    private var currentReleaseNotesURL: URL?

    func parse(data: Data) -> [AppcastItem] {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return items
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        currentElement = elementName
        if elementName.lowercased() == "item" {
            currentShortVersion = ""
            currentVersion = ""
            currentEnclosureURL = nil
            currentEdSignature = nil
            currentReleaseNotesURL = nil
        } else if elementName.lowercased() == "enclosure" {
            if let urlStr = attributeDict["url"] {
                currentEnclosureURL = URL(string: urlStr)
            }
            currentEdSignature = attributeDict["sparkle:edSignature"] ?? attributeDict["edSignature"]
            if let ver = attributeDict["sparkle:version"] ?? attributeDict["version"] {
                currentVersion = ver
            }
            if let shortVer = attributeDict["sparkle:shortVersionString"] ?? attributeDict["shortVersionString"] {
                currentShortVersion = shortVer
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        switch currentElement.lowercased() {
        case "sparkle:shortversionstring", "shortversionstring":
            currentShortVersion += trimmed
        case "sparkle:version", "version":
            currentVersion += trimmed
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if elementName.lowercased() == "item" {
            let ver = currentShortVersion.isEmpty ? currentVersion : currentShortVersion
            if !ver.isEmpty {
                items.append(
                    AppcastItem(
                        version: currentVersion,
                        shortVersion: ver,
                        downloadURL: currentEnclosureURL,
                        releaseNotesURL: currentReleaseNotesURL,
                        edSignature: currentEdSignature
                    )
                )
            }
        }
        currentElement = ""
    }
}

// MARK: - GitHub Auto Update Checker & Fallback
struct GitHubReleaseInfo: Decodable {
    let tagName: String
    let htmlUrl: String
    let name: String?
    let body: String?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlUrl = "html_url"
        case name
        case body
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    @Published var latestVersion: String? = nil
    @Published var releaseURL: URL? = nil
    @Published var downloadURL: URL? = nil
    @Published var hasUpdate: Bool = false
    @Published var isChecking: Bool = false
    @Published var statusMessage: String? = nil

    var currentVersion: String { AppVersion.tag }

    private let appcastFeedURL = URL(string: "https://raw.githubusercontent.com/mic1491/Battery-Logger-macOS/main/appcast.xml")
    private let gitHubReleaseAPIURL = URL(string: "https://api.github.com/repos/mic1491/Battery-Logger-macOS/releases/latest")

    func checkForUpdates(silent: Bool = true) {
        guard !isChecking else { return }
        isChecking = true
        if !silent { statusMessage = "正在檢查更新…" }

        Task {
            // 1. 優先嘗試讀取 Sparkle 相容之 appcast.xml
            if let feedURL = appcastFeedURL,
               let (data, response) = try? await URLSession.shared.data(from: feedURL),
               let http = response as? HTTPURLResponse, http.statusCode == 200 {
                let items = AppcastFeedParser().parse(data: data)
                if let latest = items.first {
                    let remoteVer = latest.shortVersion
                    if AppVersion.isNewer(remote: remoteVer, than: AppVersion.short) {
                        self.latestVersion = remoteVer
                        self.downloadURL = latest.downloadURL
                        self.releaseURL = latest.releaseNotesURL ?? URL(string: "https://github.com/mic1491/Battery-Logger-macOS/releases")
                        self.hasUpdate = true
                        self.isChecking = false
                        if !silent { self.statusMessage = "發現新版本 \(remoteVer)！" }
                        return
                    } else {
                        self.hasUpdate = false
                        self.isChecking = false
                        if !silent { self.statusMessage = "已是最新版本 (\(self.currentVersion))" }
                        return
                    }
                }
            }

            // 2. Fallback: GitHub Releases API
            guard let apiURL = self.gitHubReleaseAPIURL else {
                self.isChecking = false
                return
            }

            var request = URLRequest(url: apiURL)
            request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 8.0

            do {
                let (data, _) = try await URLSession.shared.data(for: request)
                let release = try JSONDecoder().decode(GitHubReleaseInfo.self, from: data)
                let remoteTag = release.tagName.trimmingCharacters(in: .whitespacesAndNewlines)

                self.isChecking = false
                if AppVersion.isNewer(remote: remoteTag, than: AppVersion.short) {
                    self.latestVersion = remoteTag
                    self.releaseURL = URL(string: release.htmlUrl)
                    self.downloadURL = URL(string: "https://github.com/mic1491/Battery-Logger-macOS/releases/download/\(remoteTag)/Battery_Logger_macOS_\(remoteTag).dmg")
                    self.hasUpdate = true
                    if !silent { self.statusMessage = "發現新版本 \(remoteTag)！" }
                } else {
                    self.hasUpdate = false
                    if !silent { self.statusMessage = "已是最新版本 (\(self.currentVersion))" }
                }
            } catch {
                self.isChecking = false
                if !silent { self.statusMessage = "暫時無法取得更新資訊" }
            }
        }
    }
}

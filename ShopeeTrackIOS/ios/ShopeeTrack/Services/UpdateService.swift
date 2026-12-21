import Foundation
import UIKit

struct UpdateManifest: Identifiable, Equatable {
    var id: String { "\(version)-\(build)" }
    let version: String
    let build: Int
    let notes: String
    let publishedAt: String
    let trollStoreIpaURL: String?
    let unsignedIpaURL: String?
    let releasePageURL: String?
    let sourceLabel: String

    var preferredIpaURL: String? {
        trollStoreIpaURL ?? unsignedIpaURL
    }
}

/// Kiểm tra bản cập nhật mới từ Companion Server (`/api/app-update.json`) hoặc GitHub Releases (`latest-ipa`),
/// hỗ trợ cài đặt đè 1 chạm qua TrollStore (`apple-magnifier://`), AltStore (`altstore://`), SideStore (`sidestore://`).
actor UpdateService {
    static let shared = UpdateService()

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 10
        cfg.timeoutIntervalForResource = 15
        return URLSession(configuration: cfg)
    }()

    func checkForUpdate(config: TrackingAPIConfig) async -> UpdateManifest? {
        // 1. Ưu tiên kiểm tra Companion Server nếu có cấu hình
        let serverBase = config.companionServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !serverBase.isEmpty,
           let localUpdate = await fetchFromCompanionServer(baseURL: serverBase),
           isNewer(manifest: localUpdate) {
            return localUpdate
        }

        // 2. Kiểm tra từ GitHub Releases (owner/repo)
        let repoSlug = config.githubUpdateRepo.trimmingCharacters(in: .whitespacesAndNewlines)
        if !repoSlug.isEmpty,
           let ghUpdate = await fetchFromGitHubReleases(repoSlug: repoSlug),
           isNewer(manifest: ghUpdate) {
            return ghUpdate
        }

        return nil
    }

    func isNewer(manifest: UpdateManifest) -> Bool {
        if manifest.build > AppVersion.build {
            return true
        }
        return compareSemver(manifest.version, AppVersion.version) > 0
    }

    private func compareSemver(_ lhs: String, _ rhs: String) -> Int {
        let a = lhs.split(separator: ".").compactMap { Int($0) }
        let b = rhs.split(separator: ".").compactMap { Int($0) }
        let count = max(a.count, b.count)
        for i in 0..<count {
            let va = i < a.count ? a[i] : 0
            let vb = i < b.count ? b[i] : 0
            if va != vb { return va > vb ? 1 : -1 }
        }
        return 0
    }

    private func fetchFromCompanionServer(baseURL: String) async -> UpdateManifest? {
        let clean = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        guard let url = URL(string: "\(clean)/api/app-update.json") else { return nil }
        do {
            let (data, resp) = try await session.data(from: url)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

            let version = (json["version"] as? String) ?? AppVersion.version
            let build = (json["build"] as? Int) ?? Int(json["build"] as? String ?? "") ?? 0
            let notes = (json["notes"] as? String) ?? "Bản cập nhật mới từ Companion Server"
            let updatedAt = (json["updatedAt"] as? String) ?? ""
            let trollURL = json["trollStoreIpaURL"] as? String
            let unsignedURL = json["unsignedIpaURL"] as? String

            return UpdateManifest(
                version: version,
                build: build,
                notes: notes,
                publishedAt: updatedAt,
                trollStoreIpaURL: trollURL,
                unsignedIpaURL: unsignedURL,
                releasePageURL: clean,
                sourceLabel: "Companion Server"
            )
        } catch {
            return nil
        }
    }

    private func fetchFromGitHubReleases(repoSlug: String) async -> UpdateManifest? {
        let cleanSlug = repoSlug
            .replacingOccurrences(of: "https://github.com/", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let candidates = [
            "https://api.github.com/repos/\(cleanSlug)/releases/tags/latest-ipa",
            "https://api.github.com/repos/\(cleanSlug)/releases/latest"
        ]

        for endpoint in candidates {
            guard let url = URL(string: endpoint) else { continue }
            var req = URLRequest(url: url)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("ShopeeTrack-iOS/\(AppVersion.version)", forHTTPHeaderField: "User-Agent")

            do {
                let (data, resp) = try await session.data(for: req)
                guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

                let assets = (json["assets"] as? [[String: Any]]) ?? []
                var trollURL: String?
                var unsignedURL: String?
                var manifestAssetURL: String?

                for asset in assets {
                    let name = ((asset["name"] as? String) ?? "").lowercased()
                    let dl = asset["browser_download_url"] as? String
                    if name.contains("trollstore") && name.hasSuffix(".ipa") {
                        trollURL = dl
                    } else if name.hasSuffix(".ipa") {
                        unsignedURL = dl
                    } else if name == "update-manifest.json" {
                        manifestAssetURL = dl
                    }
                }

                // Nếu release có đính kèm update-manifest.json, đọc build & notes chính xác từ đó
                if let mURLStr = manifestAssetURL, let mURL = URL(string: mURLStr),
                   let (mData, mResp) = try? await session.data(from: mURL),
                   let mHttp = mResp as? HTTPURLResponse, mHttp.statusCode == 200,
                   let mJson = try? JSONSerialization.jsonObject(with: mData) as? [String: Any] {
                    let version = (mJson["version"] as? String) ?? AppVersion.version
                    let build = (mJson["build"] as? Int) ?? 0
                    let notes = (mJson["notes"] as? String) ?? (json["body"] as? String) ?? "Bản build mới từ GitHub Actions"
                    let updatedAt = (mJson["updatedAt"] as? String) ?? (json["published_at"] as? String) ?? ""
                    return UpdateManifest(
                        version: version,
                        build: build,
                        notes: notes,
                        publishedAt: updatedAt,
                        trollStoreIpaURL: trollURL,
                        unsignedIpaURL: unsignedURL,
                        releasePageURL: json["html_url"] as? String,
                        sourceLabel: "GitHub Releases"
                    )
                }

                let tagName = ((json["tag_name"] as? String) ?? "1.0.0").replacingOccurrences(of: "v", with: "")
                let body = (json["body"] as? String) ?? "Bản cập nhật mới từ GitHub Releases"
                let publishedAt = (json["published_at"] as? String) ?? ""
                return UpdateManifest(
                    version: tagName == "latest-ipa" ? AppVersion.version : tagName,
                    build: AppVersion.build + 1,
                    notes: body,
                    publishedAt: publishedAt,
                    trollStoreIpaURL: trollURL,
                    unsignedIpaURL: unsignedURL,
                    releasePageURL: json["html_url"] as? String,
                    sourceLabel: "GitHub Releases"
                )
            } catch {
                continue
            }
        }
        return nil
    }

    // MARK: - Deep-link Installer Builders
    nonisolated static func trollStoreInstallURL(ipaURL: String) -> URL? {
        guard let encoded = ipaURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "apple-magnifier://install?url=\(encoded)")
    }

    nonisolated static func altStoreInstallURL(ipaURL: String) -> URL? {
        guard let encoded = ipaURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "altstore://install?url=\(encoded)")
    }

    nonisolated static func sideStoreInstallURL(ipaURL: String) -> URL? {
        guard let encoded = ipaURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "sidestore://install?url=\(encoded)")
    }
}

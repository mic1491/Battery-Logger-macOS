import Foundation

/// 單一版本號來源（Single Source of Truth），由 Info.plist 動態讀取
public enum AppVersion {
    public static let short: String = {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0.0.0"
    }()

    public static let build: String = {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
    }()

    public static var tag: String {
        "v\(short)"
    }

    public static var display: String {
        "v\(short) (Build \(build))"
    }

    /// 將版本字串（例如 "vX.Y.Z" 或 "X.Y.Z"）解析為整數陣列供語意化比較
    public static func parseComponents(_ versionString: String) -> [Int] {
        let cleaned = versionString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
        let core = cleaned.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? cleaned
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// 語意化版本比較：若 remote 比 local 新則回傳 true
    public static func isNewer(remote: String, than local: String = short) -> Bool {
        let r = parseComponents(remote)
        let l = parseComponents(local)
        let count = max(r.count, l.count)
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv {
                return rv > lv
            }
        }
        return false
    }
}

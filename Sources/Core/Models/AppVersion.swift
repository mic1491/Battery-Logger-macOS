import Foundation

/// 單一來源版本管理與語意化版本比對工具
public enum AppVersion {
    public static var short: String {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String, !v.isEmpty {
            return v
        }
        return "0.0.0"
    }

    public static var build: String {
        if let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String, !b.isEmpty {
            return b
        }
        return "0"
    }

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
            .replacingOccurrences(of: "^[vV]+", with: "", options: .regularExpression)
        let core = cleaned.split(separator: "-").first.map(String.init) ?? cleaned
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// 語意化比較：當 remote > current 時回傳 true（例如 2.0.10 > 2.0.2 為 true）
    public static func isNewer(remote: String, than current: String = short) -> Bool {
        let r = parseComponents(remote)
        let c = parseComponents(current)
        let count = max(r.count, c.count)
        guard count > 0 else { return false }
        for i in 0..<count {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv != cv {
                return rv > cv
            }
        }
        return false
    }
}

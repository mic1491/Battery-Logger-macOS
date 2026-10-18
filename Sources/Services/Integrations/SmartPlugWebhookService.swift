import Foundation

/// 智慧插座 HTTP Webhook 連動服務（支援 Home Assistant、Shelly、Tapo、IFTTT 等）
public enum SmartPlugWebhookService {
    public static func trigger(urlString: String) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.hasPrefix("http") == true else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5
        URLSession.shared.dataTask(with: req) { _, _, _ in }.resume()
    }
}

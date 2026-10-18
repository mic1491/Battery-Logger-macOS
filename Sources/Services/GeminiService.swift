import SwiftUI
import AppKit
import Foundation

// MARK: - Gemini API Codable 結構

private struct GeminiPart: Codable {
    let text: String
}

private struct GeminiContent: Codable {
    let role: String?
    let parts: [GeminiPart]
}

private struct GeminiGenerationConfig: Codable {
    let temperature: Double
    let maxOutputTokens: Int
}

private struct GeminiGenerateContentRequest: Codable {
    let systemInstruction: GeminiContent
    let contents: [GeminiContent]
    let generationConfig: GeminiGenerationConfig

    enum CodingKeys: String, CodingKey {
        case systemInstruction = "system_instruction"
        case contents
        case generationConfig
    }
}

private struct GeminiCandidate: Codable {
    let content: GeminiContent?
}

private struct GeminiGenerateContentResponse: Codable {
    let candidates: [GeminiCandidate]?
}

/// Google Gemini AI 電池診斷與互動顧問服務（使用 Keychain 安全儲存與 Header 驗證）
@MainActor
final class GeminiService: ObservableObject {
    static let shared = GeminiService()

    static let availableModels: [(id: String, label: String)] = [
        ("gemini-2.5-flash", "Gemini 2.5 Flash (最新極速推薦)"),
        ("gemini-2.5-pro", "Gemini 2.5 Pro (深度電化學推理)"),
        ("gemini-2.0-flash", "Gemini 2.0 Flash (穩定高速)")
    ]
    static let defaultModel = "gemini-2.5-flash"

    @Published var isQuerying = false
    @Published var lastResponse: String?
    @Published var errorMessage: String?

    private init() {
        KeychainStore.migrateFromUserDefaultsIfNeeded()
        let savedModel = UserDefaults.standard.string(forKey: "geminiSelectedModel") ?? Self.defaultModel
        if savedModel.contains("1.5") || !Self.availableModels.contains(where: { $0.id == savedModel }) {
            UserDefaults.standard.set(Self.defaultModel, forKey: "geminiSelectedModel")
        }
    }

    var apiKey: String {
        get {
            KeychainStore.migrateFromUserDefaultsIfNeeded()
            return KeychainStore.readKey() ?? ""
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            KeychainStore.saveKey(trimmed)
            objectWillChange.send()
        }
    }

    var selectedModel: String {
        get {
            let saved = UserDefaults.standard.string(forKey: "geminiSelectedModel") ?? Self.defaultModel
            if saved.contains("1.5") || saved.isEmpty {
                return Self.defaultModel
            }
            return saved
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "geminiSelectedModel")
            objectWillChange.send()
        }
    }

    var autoSpeakResponse: Bool {
        get { UserDefaults.standard.object(forKey: "geminiAutoSpeak") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "geminiAutoSpeak") }
    }

    func generateResponse(
        prompt: String,
        snapshot: BatterySnapshot,
        skin: BuddySkin,
        topVampires: [EnergyVampireApp],
        limit: Int?
    ) async -> String {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            return "長官，尚未設定 Gemini API Key。請點擊「偏好設定」>「Google Gemini AI」輸入您的 API Key 即可啟動大腦！"
        }

        isQuerying = true
        errorMessage = nil

        let isIronMan = skin == .arcReactor
        let systemPrompt = """
        You are an advanced AI battery engineer and personal companion inside a Mac system.
        Persona: \(isIronMan ? "You are J.A.R.V.I.S., Tony Stark's sophisticated AI butler. Respond in witty, concise, highly professional British butler style. You may speak in Traditional Chinese or English when appropriate." : "You are a friendly, scientifically knowledgeable Mac battery guardian and energy advisor. Speak in warm, polite Traditional Chinese.")

        Current Real-time Mac Hardware Telemetry:
        • Device: \(snapshot.model) (\(snapshot.processor), \(snapshot.memory))
        • macOS: \(snapshot.macOS)
        • Battery Level: \(snapshot.percent.map { "\($0)%" } ?? "Unknown")
        • Power State: \(snapshot.externalPower == true ? "Connected to AC Charger" : "Discharging on Battery")
        • Charging Status: \(snapshot.powerStatusText)
        • Voltage: \(snapshot.voltage.map { "\(Double($0)/1000.0)V" } ?? "Unknown")
        • Wattage: \(snapshot.charging == true ? (snapshot.chargeWatts.map { "+\(String(format: "%.1f", $0))W" } ?? "0W") : (snapshot.dischargeWatts.map { "-\(String(format: "%.1f", $0))W" } ?? "0W"))
        • Temperature: \(snapshot.temperature.map { String(format: "%.1f°C", $0) } ?? "Unknown")
        • Battery Health (SOH): \(snapshot.healthPercent.map { String(format: "%.1f%%", $0) } ?? "Unknown")
        • Cycles: \(snapshot.cycles.map { "\($0) cycles" } ?? "Unknown")
        • Cell Imbalance: \(snapshot.cellBalanceText)
        • Hardware Charge Limit: \(limit.map { "\($0)%" } ?? "100%")
        • Active Top Energy Apps: \(topVampires.map { "\($0.name) (\(String(format: "%.0f", $0.cpuPercent))% CPU)" }.joined(separator: ", "))

        Instructions:
        1. Keep responses concise (under 120 words unless requested detailed report), direct, and actionable.
        2. Incorporate real battery electrochemistry (e.g. 30%-80% shallow charge cycles, avoidance of 4.3V high voltage stress, thermal safeguards).
        3. Maintain persona perfectly!
        """

        let model = selectedModel
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else {
            isQuerying = false
            return "API 網址格式錯誤。"
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")

        let payload = GeminiGenerateContentRequest(
            systemInstruction: GeminiContent(role: nil, parts: [GeminiPart(text: systemPrompt)]),
            contents: [
                GeminiContent(role: "user", parts: [GeminiPart(text: prompt)])
            ],
            generationConfig: GeminiGenerationConfig(temperature: 0.7, maxOutputTokens: 600)
        )

        guard let httpData = try? JSONEncoder().encode(payload) else {
            isQuerying = false
            return "無法序列化請求資料。"
        }
        request.httpBody = httpData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            isQuerying = false

            if let httpResp = response as? HTTPURLResponse, httpResp.statusCode != 200 {
                let errText = String(data: data, encoding: .utf8) ?? "未知錯誤"
                return "Gemini API 呼叫失敗 (\(httpResp.statusCode))：\(errText.prefix(100))"
            }

            let decoded = try JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data)
            guard let text = decoded.candidates?.first?.content?.parts.first?.text, !text.isEmpty else {
                return "無法解析 Gemini 回應內容。"
            }

            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            self.lastResponse = trimmed

            if autoSpeakResponse {
                VoicePromptManager.shared.speak(text: trimmed, isJarvis: isIronMan)
            }

            return trimmed
        } catch {
            isQuerying = false
            self.errorMessage = error.localizedDescription
            return "連線失敗：\(error.localizedDescription)"
        }
    }
}

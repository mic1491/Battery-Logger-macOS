import Foundation

/// iMessage 跨裝置充電達標推播整合服務
public enum IMessageNotifier {
    public static func send(target: String, content: String) -> (success: Bool, error: String?) {
        let cleanTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTarget.isEmpty else {
            return (false, "請先輸入接收者的電話號碼或 Apple ID 信箱")
        }
        let escapedTarget = cleanTarget
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let escapedContent = content
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let scriptText = """
        tell application "Messages"
            set targetService to 1st service whose service type = iMessage
            set targetBuddy to buddy "\(escapedTarget)" of targetService
            send "\(escapedContent)" to targetBuddy
        end tell
        """
        var errorDict: NSDictionary?
        if let script = NSAppleScript(source: scriptText) {
            script.executeAndReturnError(&errorDict)
            if let err = errorDict {
                let msg = err[NSAppleScript.errorMessage] as? String ?? "未知 AppleScript 錯誤"
                return (false, msg)
            }
            return (true, nil)
        }
        return (false, "無法建立 AppleScript 實例")
    }
}

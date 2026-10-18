import SwiftUI

extension BatteryImpactAnalysis.Level {
    var color: Color {
        switch self {
        case .optimal: return .green
        case .good: return .blue
        case .warning: return .orange
        case .danger: return .red
        }
    }
}

extension BatterySnapshot.SwellRiskLevel {
    var color: Color {
        switch self {
        case .minimal: return .green
        case .mild: return .yellow
        case .severeWarning: return .red
        }
    }
}

extension BatterySnapshot.CableGrade {
    var color: Color {
        switch self {
        case .excellent: return .green
        case .good: return .blue
        case .fair: return .orange
        case .warningPoor: return .red
        }
    }
}

extension BatterySnapshot.MagSafeLedState {
    var color: Color {
        switch self {
        case .amber: return .orange
        case .green: return .green
        case .off: return .secondary
        }
    }
}

extension BatterySnapshot {
    var batteryIconColor: Color {
        if charging == true { return .green }
        guard let percent else { return .secondary }
        if percent <= 20 { return .red }
        if percent <= 35 { return .orange }
        return .accentColor
    }
}

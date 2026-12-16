import SwiftUI

extension ActionPriority { var tint: Color { PriorityTone(level).color } }
struct PriorityTone: Identifiable {
  var level: String
  init(_ level: String) { self.level = level }
  var id: String { level }
  static let all = ["critical", "high", "medium", "normal", "low"].map { PriorityTone($0) }
  var label: String {
    switch level {
    case "critical": return "Critical"
    case "high": return "High"
    case "medium": return "Medium"
    case "low": return "Backlog"
    default: return "Normal"
    }
  }
  var rank: Int {
    switch level {
    case "critical": return 5
    case "high": return 4
    case "medium": return 3
    case "low": return 1
    default: return 2
    }
  }
  var color: Color {
    switch level {
    case "critical": return Theme.adaptive(0xF4717F, 0xB8273A)
    case "high": return Theme.adaptive(0xF5AA68, 0xA65415)
    case "medium": return Theme.adaptive(0xE8CB6B, 0x896500)
    case "low": return Theme.adaptive(0x929CAC, 0x526174)
    default: return Theme.adaptive(0x77ADFF, 0x245EC0)
    }
  }
  var symbol: String {
    level == "critical"
      ? "exclamationmark.circle.fill" : level == "high" ? "arrow.up.right" : "circle.fill"
  }
}
extension AppData {
  var reviewPriorityCounts: [String: Int] {
    let ids = Set(population("review")?.ids ?? [])
    return Dictionary(
      grouping: jobs.filter { ids.contains($0.id) }, by: { $0.actionPriority?.level ?? "normal" }
    ).mapValues(\.count)
  }
}

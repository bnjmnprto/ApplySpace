import SwiftUI

/// Both windows resolve every metric through the main snapshot's population contract.
enum WorkspaceMetric: String, CaseIterable, Identifiable {
  case saved, activeJobs, internships, documents, evaluated, strong, submitted, interviews, offers,
    rejections, followups, pending
  var id: String { rawValue }
  var population: String {
    switch self {
    case .saved: return "all"
    case .activeJobs: return "active-jobs"
    case .internships: return "internships"
    case .documents: return "document-review-items"
    case .evaluated: return "evaluated"
    case .strong: return "strong"
    case .submitted: return "submitted-history"
    case .interviews: return "stage:Interviewing"
    case .offers: return "stage:Offer received"
    case .rejections: return "stage:Rejected"
    case .followups: return "followups"
    case .pending: return "pending"
    }
  }
  var title: String {
    switch self {
    case .saved: return "Saved opportunities"
    case .activeJobs: return "Active jobs"
    case .internships: return "Active internships"
    case .documents: return "Documents to review"
    case .evaluated: return "Evaluated opportunities"
    case .strong: return "Strong matches"
    case .submitted: return "Applications submitted"
    case .interviews: return "Interviews scheduled"
    case .offers: return "Offers received"
    case .rejections: return "Rejections"
    case .followups: return "Follow-ups due"
    case .pending: return "Awaiting evaluation"
    }
  }
  var symbol: String {
    switch self {
    case .saved, .activeJobs: return "briefcase"
    case .internships: return "graduationcap"
    case .documents: return "doc.text"
    case .evaluated: return "doc.text.magnifyingglass"
    case .strong: return "scope"
    case .submitted: return "paperplane"
    case .interviews: return "calendar"
    case .offers: return "gift"
    case .rejections: return "xmark.circle"
    case .followups: return "bell"
    case .pending: return "hourglass"
    }
  }
  var tint: Color {
    switch self {
    case .internships, .evaluated, .interviews: return Theme.purple
    case .documents: return Theme.warning
    case .strong, .offers: return Theme.success
    case .rejections: return Theme.danger
    case .submitted: return .cyan
    default: return Theme.blue
    }
  }
  func count(_ data: AppData) -> Int { data.count(population) }
  func detail(_ data: AppData) -> String {
    data.population(population)?.definition
      ?? "Refresh Dashboard to load the shared metric definition."
  }
  static let monitorDefault: [Self] = [
    .saved, .activeJobs, .internships, .documents, .submitted, .evaluated, .interviews, .offers,
    .rejections,
  ]
  static let dashboardDefault: [Self] = [.saved, .strong, .submitted, .interviews]
  static func decode(_ raw: String, defaults: [Self]) -> [Self] {
    guard let values = try? JSONDecoder().decode([String].self, from: Data(raw.utf8)) else {
      return defaults
    }
    var seen = Set<String>()
    return values.compactMap { v in
      guard seen.insert(v).inserted else { return nil }
      return Self(rawValue: v)
    }
  }
  static func encode(_ values: [Self]) -> String {
    String(data: (try? JSONEncoder().encode(values.map(\.rawValue))) ?? Data(), encoding: .utf8)
      ?? "[]"
  }
}

struct MetricChooser: View {
  @Binding var raw: String
  var defaults: [WorkspaceMetric]
  private var chosen: [WorkspaceMetric] { WorkspaceMetric.decode(raw, defaults: defaults) }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Displayed statistics").font(.headline)
      ForEach(WorkspaceMetric.allCases) { m in
        HStack {
          Toggle(
            m.title,
            isOn: Binding(
              get: { chosen.contains(m) },
              set: { enabled in
                var next = chosen
                if enabled { next.append(m) } else { next.removeAll { $0 == m } }
                raw = WorkspaceMetric.encode(next)
              })
          ).toggleStyle(.checkbox)
          Spacer()
          if let i = chosen.firstIndex(of: m) {
            Button {
              var n = chosen
              n.swapAt(i, i - 1)
              raw = WorkspaceMetric.encode(n)
            } label: {
              Image(systemName: "chevron.up")
            }.disabled(i == 0).help("Move earlier")
            Button {
              var n = chosen
              n.swapAt(i, i + 1)
              raw = WorkspaceMetric.encode(n)
            } label: {
              Image(systemName: "chevron.down")
            }.disabled(i == chosen.count - 1).help("Move later")
          }
        }
      }
      Button("Restore default statistics") { raw = WorkspaceMetric.encode(defaults) }
    }.buttonStyle(.borderless).padding(18).frame(width: 310)
  }
}

import AppKit
import SwiftUI

func premiumRun(_ command: String, _ input: [String: Any] = [:]) async -> (code: Int32, out: String)
{
  let folder = URL(fileURLWithPath: careerOpsRoot + "/local/app/requests", isDirectory: true)
  let file = folder.appendingPathComponent(UUID().uuidString + ".json")
  do {
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let bytes = try JSONSerialization.data(withJSONObject: input)
    try bytes.write(to: file, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    defer { try? FileManager.default.removeItem(at: file) }
    return await runNode(["local/tools/premium-action.mjs", command, file.path])
  } catch { return (2, centerJSON(["ok": false, "message": error.localizedDescription])) }
}
struct RecommendationGroup: Decodable, Identifiable {
  var id: String
  var title: String
  var items: [RecommendationItem]
}
struct RecommendationItem: Decodable, Identifiable {
  var id: String
  var title: String
  var company: String
  var reason: String
  var verified: Bool
  var score: Int?
}
struct EmployerProfile: Decodable, Identifiable {
  var id: String
  var company: String
  var industry: String
  var overview: String
  var jobIds: [String]
  var active: Int
  var submitted: Int
  var sources: [String]
  var compensation: [String]
  var skills: [String]
}
struct WorkspaceEvent: Codable, Identifiable {
  var id: String
  var jobId: String
  var kind: String
  var title: String
  var start: String
  var end: String?
  var notes: String
  var source: String
  var allDay: Bool
}
struct LibraryMaster: Decodable, Identifiable {
  var id: String
  var kind: String
  var name: String
  var source: String
  var docx: String?
  var pdf: String?
}
struct SkillProgress: Decodable, Identifiable {
  var skill: String
  var status: String
  var evidence: String
  var at: String
  var id: String { skill }
}
struct PremiumData: Decodable {
  var groups: [RecommendationGroup]
  var employers: [EmployerProfile]
  var events: [WorkspaceEvent]
  var masters: [LibraryMaster]
  var progress: [SkillProgress]
}
@MainActor final class PremiumStore: ObservableObject {
  @Published var data: PremiumData?
  @Published var error = ""
  @Published var busy = false
  func load() async {
    busy = true
    defer { busy = false }
    let r = await premiumRun("read")
    if r.code == 0, let d = try? JSONDecoder().decode(PremiumData.self, from: Data(r.out.utf8)) {
      data = d
      error = ""
    } else {
      error =
        (try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8)))?.message
        ?? "Unable to load saved workspace"
    }
  }
  func save(_ command: String, _ input: [String: Any]) async -> Bool {
    busy = true
    let r = await premiumRun(command, input)
    busy = false
    let value = try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8))
    error = value?.message ?? r.out
    if r.code == 0 {
      await load()
      return true
    }
    return false
  }
}

struct ApplicationBoard: View {
  @EnvironmentObject var store: Store
  var data: AppData
  var jobs: [Job]
  @AppStorage("applicationBoardColumnsV1", store: Theme.shared) private var columnsRaw =
    "Preparing,Applied,Interviewing,Offers"
  @State private var selected: Job?
  @State private var moveJob: Job?
  @State private var target = ""
  @State private var confirming = false
  @State private var submission: Job?
  @State private var message = ""
  private let all = [
    "Preparing", "Ready to apply", "Applied", "Interviewing", "Offers", "Rejected", "Withdrawn",
    "Archived",
  ]
  private var columns: [String] {
    let c = columnsRaw.split(separator: ",").map(String.init).filter { all.contains($0) }
    return c.isEmpty ? ["Preparing", "Applied", "Interviewing", "Offers"] : c
  }
  private func stage(_ j: Job) -> String {
    switch j.workflow?.stage {
    case "Not started": return "Preparing"
    case "Submitted": return "Applied"
    case "Offer received": return "Offers"
    default: return j.workflow?.stage ?? "Preparing"
    }
  }
  private func tint(_ s: String) -> Color {
    s == "Preparing" || s == "Ready to apply"
      ? Theme.warning
      : s == "Interviewing"
        ? Theme.purple
        : s == "Offers"
          ? Theme.success
          : s == "Rejected"
            ? Theme.danger : s == "Archived" || s == "Withdrawn" ? Theme.muted : Theme.blue
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Application board").font(.system(size: 20, weight: .semibold))
        Spacer()
        Menu("Columns") {
          ForEach(all, id: \.self) { s in
            Toggle(
              s,
              isOn: Binding(
                get: { columns.contains(s) },
                set: { on in
                  var n = columns
                  if on { n.append(s) } else { n.removeAll { $0 == s } }
                  if !n.isEmpty { columnsRaw = n.joined(separator: ",") }
                }))
          }
          Button("Restore four columns") { columnsRaw = "Preparing,Applied,Interviewing,Offers" }
        }
      }
      Text(
        "Preparing includes unsubmitted opportunities. Drag to propose a change; confirm actual outcomes. Hidden stages remain available in Columns."
      ).font(.system(size: 10)).foregroundStyle(Theme.muted)
      if !message.isEmpty { Text(message).font(.caption).foregroundStyle(Theme.warning) }
      Text(
        "\(jobs.filter{columns.contains(stage($0))}.count) of \(jobs.count) filtered records in displayed columns"
      ).font(.system(size: 10)).foregroundStyle(Theme.muted)
      GeometryReader { g in
        ScrollView(.horizontal) {
          HStack(alignment: .top, spacing: 12) {
            ForEach(columns, id: \.self) { s in
              VStack(alignment: .leading, spacing: 12) {
                HStack {
                  Text(s).font(.system(size: 15, weight: .medium)).foregroundStyle(tint(s))
                  Spacer()
                  Text("\(jobs.filter{stage($0)==s}.count)").font(.caption).foregroundStyle(
                    Theme.muted)
                }
                ScrollView {
                  LazyVStack(spacing: 10) {
                    ForEach(jobs.filter { stage($0) == s }) { j in boardCard(j) }
                    if jobs.filter({ stage($0) == s }).isEmpty {
                      Text("No applications in this stage").font(.caption).foregroundStyle(
                        Theme.muted
                      ).frame(maxWidth: .infinity, minHeight: 100)
                    }
                  }
                }.frame(maxHeight: .infinity)
              }.padding(13).frame(
                width: max(
                  210, (g.size.width - Double(columns.count - 1) * 12) / Double(columns.count))
              ).background(Theme.card, in: RoundedRectangle(cornerRadius: 11)).dropDestination(
                for: String.self
              ) { ids, _ in
                guard let id = ids.first, let job = jobs.first(where: { $0.id == id }),
                  stage(job) != s
                else { return false }
                propose(job, s)
                return true
              }
            }
          }.padding(.bottom, 6)
        }
      }
    }.sheet(item: $selected) { j in
      ScrollView {
        if let e = data.center?.entries.first(where: { $0.jobId == j.id }) {
          VStack(alignment: .trailing) {
            Button("Done") { selected = nil }
            CenterJobDetail(job: j, entry: e, next: {})
          }.padding(22)
        }
      }.frame(width: 720, height: 700)
    }.sheet(item: $submission) { j in CenterPreflight(job: j) }
      .confirmationDialog("Record confirmed lifecycle change?", isPresented: $confirming) {
        Button("Confirm \(target)") {
          guard let j = moveJob else { return }
          Task {
            let r = await premiumRun(
              "board-move",
              [
                "jobId": j.id, "target": target, "expectedStatus": j.status,
                "expectedStage": j.workflow?.stage ?? "Not started", "confirmed": true,
              ])
            message =
              (try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8)))?.message
              ?? r.out
            await store.regenerate()
          }
        }
      } message: {
        Text(
          "\(moveJob?.company ?? "") · \(target). This records your actual decision or employer outcome locally. It does not contact an employer. Existing approvals and history are retained."
        )
      }
  }
  private func propose(_ j: Job, _ stage: String) {
    if stage == "Applied" {
      submission = j
      message =
        "Confirm your actual employer-site submission through Review & Apply; moving a card alone never records it."
    } else {
      moveJob = j
      target = stage
      confirming = true
    }
  }
  private func boardCard(_ j: Job) -> some View {
    Button {
      selected = j
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        Text(j.title).font(.system(size: 13, weight: .medium)).lineLimit(3)
        Text(j.company).font(.system(size: 12)).foregroundStyle(Theme.muted)
        HStack {
          PriorityBadge(priority: j.actionPriority, compact: true)
          Spacer()
        }
        if let date = j.deadline {
          Text("Deadline · " + date).font(.system(size: 10)).foregroundStyle(Theme.muted)
        }
      }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
        Theme.elevated, in: RoundedRectangle(cornerRadius: 8)
      ).overlay(alignment: .leading) {
        RoundedRectangle(cornerRadius: 2).fill(j.actionPriority?.tint ?? Theme.blue).frame(width: 2)
          .padding(.vertical, 10)
      }
    }.buttonStyle(.plain).draggable(j.id).contextMenu {
      Button("Open details") { selected = j }
      Menu("Move to…") {
        ForEach(all, id: \.self) { s in Button(s) { propose(j, s) }.disabled(stage(j) == s) }
      }
    }.accessibilityHint("Use context menu Move to for keyboard stage management")
  }
}

struct GlobalSearchPalette: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) private var dismiss
  var data: AppData?
  @State private var query = ""
  @State private var chosen: Job?
  @State private var documentPath: String?
  @FocusState private var focused: Bool
  private var jobs: [Job] {
    (data?.jobs ?? []).filter {
      query.isEmpty || "\($0.company) \($0.title)".localizedCaseInsensitiveContains(query)
    }.prefix(35).map { $0 }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: "magnifyingglass")
        TextField(
          "Search opportunities, employers, applications, documents or settings", text: $query
        ).textFieldStyle(.plain).focused($focused).onSubmit { if let j = jobs.first { chosen = j } }
        Button("Esc") { dismiss() }.keyboardShortcut(.cancelAction)
      }.padding(12).background(Theme.elevated, in: RoundedRectangle(cornerRadius: 9))
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 8) {
          Text("Navigation & settings").font(.caption).foregroundStyle(Theme.muted)
          ForEach(
            Page.allCases.filter {
              query.isEmpty || $0.rawValue.localizedCaseInsensitiveContains(query)
            }
          ) { p in
            Button {
              workspaceNavigate(p)
              dismiss()
            } label: {
              Label(p.rawValue, systemImage: p.symbol).frame(
                maxWidth: .infinity, alignment: .leading)
            }
          }
          if query.isEmpty || "profile workplace settings".localizedCaseInsensitiveContains(query) {
            Button("Candidate & workplace settings") {
              NotificationCenter.default.post(
                name: Notification.Name("ApplySpaceProfileSettings"), object: nil)
              dismiss()
            }
          }
          Divider()
          Text("Opportunities & application records").font(.caption).foregroundStyle(Theme.muted)
          ForEach(jobs) { j in
            Button {
              chosen = j
            } label: {
              HStack {
                VStack(alignment: .leading) {
                  Text(j.title)
                  Text(j.company).font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Text(j.workflow?.stage ?? j.status).font(.caption)
              }
            }
          }
          Divider()
          Text("Documents").font(.caption).foregroundStyle(Theme.muted)
          ForEach(
            (data?.documents ?? []).filter {
              query.isEmpty
                || "\($0.company) \($0.title) \($0.label)".localizedCaseInsensitiveContains(query)
            }
          ) { d in Button("\(d.label) · \(d.company) · v\(d.revision)") { documentPath = d.pdf } }
        }.buttonStyle(.plain).padding(6)
      }
    }.padding(18).frame(width: 740, height: 580).background(Theme.background).onAppear {
      focused = true
    }.sheet(item: $chosen) { j in
      ScrollView {
        VStack(alignment: .trailing) {
          Button("Done") { chosen = nil }
          if let entry = data?.center?.entries.first(where: { $0.jobId == j.id }) {
            CenterJobDetail(job: j, entry: entry, next: {})
          }
        }.padding(22)
      }.frame(width: 700, height: 650)
    }.sheet(
      isPresented: Binding(get: { documentPath != nil }, set: { if !$0 { documentPath = nil } })
    ) {
      VStack {
        Button("Done") { documentPath = nil }
        if let path = documentPath { DocumentPreview(url: URL(fileURLWithPath: path)) }
      }.padding(14).frame(width: 700, height: 650)
    }
  }
}

struct EmployerWorkspace: View {
  @EnvironmentObject var store: Store
  var data: AppData
  @StateObject private var premium = PremiumStore()
  @State private var search = ""
  @State private var selected: EmployerProfile?
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Employer Intelligence").font(.largeTitle.bold())
        Text(
          "Observed employer evidence · individual postings never establish company-wide policies"
        ).foregroundStyle(Theme.muted)
        TextField("Search employers", text: $search).textFieldStyle(.roundedBorder)
        Text(premium.error).font(.caption)
        ForEach(
          (premium.data?.employers ?? []).filter {
            search.isEmpty || $0.company.localizedCaseInsensitiveContains(search)
          }
        ) { e in
          Button {
            selected = e
          } label: {
            PremiumPanel {
              HStack {
                VStack(alignment: .leading, spacing: 6) {
                  Text(e.company).font(.headline)
                  Text(e.industry).font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Text("\(e.active) active · \(e.submitted) submitted").font(.caption)
              }
            }
          }.buttonStyle(.plain)
        }
      }.padding(26)
    }.task { await premium.load() }.sheet(item: $selected) { e in
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          HStack {
            Text(e.company).font(.title.bold())
            Spacer()
            Button("Done") { selected = nil }
          }
          Text(e.overview).textSelection(.enabled)
          Text("Industry · " + e.industry).foregroundStyle(Theme.muted)
          Text("Captured opportunities").font(.headline)
          ForEach(data.jobs.filter { e.jobIds.contains($0.id) }) { j in
            VStack(alignment: .leading, spacing: 6) {
              Text(j.title).bold()
              Text(j.salaryText + " · " + (j.workflow?.stage ?? j.status)).font(.caption)
              WorkplaceBadge(job: j)
              CandidateMatchButton(job: j)
              Button("Original employer source") { store.open(j.url) }
            }
          }
          Text("Observed skills").font(.headline)
          Text(
            e.skills.isEmpty
              ? "No verified skill inventory captured" : e.skills.joined(separator: ", "))
          Text(
            "Sources and previous application history remain available within each opportunity. Compensation is advertised data, not an estimate."
          ).font(.caption).foregroundStyle(Theme.muted)
        }.padding(24)
      }.frame(width: 730, height: 680)
    }
  }
}
struct RecommendationWorkspace: View {
  @StateObject private var premium = PremiumStore()
  var data: AppData
  @State private var selected: Job?
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Opportunity recommendations").font(.title2.bold())
      Text(
        "Observed evidence only · unknown eligibility requires review · professional fit never substitutes for readiness"
      ).font(.caption).foregroundStyle(Theme.muted)
      if !premium.error.isEmpty { Text(premium.error) }
      ForEach(premium.data?.groups ?? []) { group in
        DisclosureGroup(group.title) {
          ForEach(group.items) { item in
            Button {
              selected = data.jobs.first { $0.id == item.id }
            } label: {
              VStack(alignment: .leading, spacing: 7) {
                Text(item.title + " · " + item.company).bold()
                Text(item.reason).font(.caption).foregroundStyle(Theme.muted)
                Text(
                  item.verified
                    ? "Geographic evidence supported · other approval gates still apply"
                    : "Geographic eligibility requires confirmation"
                ).font(.caption).foregroundStyle(item.verified ? Theme.success : Theme.warning)
              }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
                Theme.card, in: RoundedRectangle(cornerRadius: 8))
            }.buttonStyle(.plain)
          }
          if group.items.isEmpty {
            Text("No qualifying observed records in this category.").font(.caption).foregroundStyle(
              Theme.muted)
          }
        }
      }
    }.task { await premium.load() }.sheet(item: $selected) { j in CandidateMatchAnalysis(job: j) }
  }
}

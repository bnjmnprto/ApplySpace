import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ResumeAnalysis: Decodable {
  struct Term: Decodable, Identifiable {
    var label: String
    var importance: String
    var state: String
    var evidence: String
    var id: String { label }
  }
  var name: String
  var text: String
  var characters: Int
  var words: Int
  var warnings: [String]
  var terms: [Term]
  var diff: [String]
  var notes: String
}
struct ResumeIntelligenceView: View {
  @EnvironmentObject var store: Store
  var data: AppData
  @StateObject private var premium = PremiumStore()
  @State private var source = ""
  @State private var comparison = ""
  @State private var job = ""
  @State private var masterName = ""
  @State private var masterKind = "resume"
  @State private var analysis: ResumeAnalysis?
  @State private var message = ""
  @State private var consent = false
  @State private var previewPath: String?
  private var choices: [(String, String)] {
    var result: [(String, String)] = (premium.data?.masters ?? []).map { ($0.id, $0.name) }
    for d in data.documents ?? [] {
      result.append((d.id, d.company + " · " + d.label + " v" + String(d.revision)))
      for h in d.history ?? [] {
        result.append(
          (d.id + "@" + String(h.revision), d.company + " · " + d.label + " v" + String(h.revision))
        )
      }
    }
    return result
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text("Résumé intelligence center").font(.largeTitle.bold())
      Text(
        "Multiple immutable sources · role-specific versions · original Word design · exact approved PDF/DOCX pairs"
      ).font(.system(size: 12)).foregroundStyle(Theme.muted)
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          PremiumPanel {
            VStack(alignment: .leading, spacing: 12) {
              Text("Master library").font(.headline)
              HStack {
                TextField("New master label", text: $masterName)
                Picker("Kind", selection: $masterKind) {
                  Text("Résumé").tag("resume")
                  Text("Cover letter").tag("cover")
                }
                Button("Import source…") { chooseMaster() }.disabled(
                  masterName.trimmingCharacters(in: .whitespaces).isEmpty)
              }
              Text(
                "Imported documents do not replace your authoritative sources or automatically establish verified profile facts. Only DOCX masters can be selected for formatting-preserving generation."
              ).font(.caption).foregroundStyle(Theme.muted)
              ForEach(premium.data?.masters ?? []) { m in
                HStack {
                  Text(m.name)
                  Text(m.kind).font(.caption).foregroundStyle(Theme.muted)
                  Spacer()
                  if let path = m.pdf { Button("Preview PDF") { previewPath = path } }
                  if let path = m.docx { Button("Preview DOCX") { previewPath = path } }
                }
              }
            }
          }
          PremiumPanel {
            VStack(alignment: .leading, spacing: 12) {
              Text("Compare a document with a role or revision").font(.headline)
              Picker("Source", selection: $source) {
                Text("Choose…").tag("")
                ForEach(choices, id: \.0) { Text($0.1).tag($0.0) }
              }
              Picker("Opportunity", selection: $job) {
                Text("No role comparison").tag("")
                ForEach(data.jobs) { Text($0.company + " · " + $0.title).tag($0.id) }
              }
              Picker("Compare revision", selection: $comparison) {
                Text("None").tag("")
                ForEach(choices.filter { $0.0 != source }, id: \.0) { Text($0.1).tag($0.0) }
              }
              Button("Analyze readability & keyword alignment") {
                Task {
                  let r = await premiumRun(
                    "resume-analysis", ["sourceId": source, "compareId": comparison, "jobId": job])
                  if r.code == 0 {
                    analysis = try? JSONDecoder().decode(
                      ResumeAnalysis.self, from: Data(r.out.utf8))
                  } else {
                    message =
                      (try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8)))?
                      .message ?? r.out
                  }
                }
              }.disabled(source.isEmpty)
              Toggle(
                "Use this DOCX master for future drafts of the selected application",
                isOn: $consent
              ).toggleStyle(.checkbox)
              Button("Confirm application-specific master") {
                Task {
                  if await premium.save(
                    "master-assign", ["masterId": source, "jobId": job, "confirmed": consent])
                  {
                    message =
                      "Master selected. Existing files stay unchanged. Regenerate and approve the new draft before use."
                  } else {
                    message = premium.error
                  }
                }
              }.disabled(
                !consent || job.isEmpty
                  || premium.data?.masters.first(where: { $0.id == source })?.docx == nil
              )
            }
          }
          Text(message).font(.caption).foregroundStyle(Theme.warning)
          if let a = analysis {
            PremiumPanel {
              VStack(alignment: .leading, spacing: 12) {
                Text(a.name).font(.headline)
                Text("\(a.words) extracted words · \(a.characters) characters").font(.caption)
                ForEach(a.warnings, id: \.self) { Text($0).foregroundStyle(Theme.warning) }
                ForEach(a.terms) { t in
                  DisclosureGroup(t.label + " · " + t.importance + " · " + t.state) {
                    Text(t.evidence).font(.caption).textSelection(.enabled)
                  }
                }
                DisclosureGroup("Extracted reading order") {
                  Text(a.text).font(.system(size: 12)).textSelection(.enabled)
                }
                DisclosureGroup("Revision content differences") {
                  ForEach(Array(a.diff.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.system(size: 11)).textSelection(.enabled)
                  }
                }
                Text(a.notes).font(.caption).foregroundStyle(Theme.muted)
              }
            }
          }
          DisclosureGroup("Document review, approval and version history") {
            DocumentLibraryView(data: data).frame(height: 650)
          }
        }.textFieldStyle(.roundedBorder)
      }
    }.padding(26).task { await premium.load() }.sheet(
      isPresented: Binding(get: { previewPath != nil }, set: { if !$0 { previewPath = nil } })
    ) {
      VStack {
        Button("Done") { previewPath = nil }
        if let path = previewPath {
          DocumentPreview(
            url: URL(fileURLWithPath: path.hasPrefix("/") ? path : careerOpsRoot + "/" + path))
        }
      }.padding(15).frame(width: 760, height: 680)
    }
  }
  private func chooseMaster() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.pdf, UTType(filenameExtension: "docx")!]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    let alert = NSAlert()
    alert.messageText = "Import an additional source master?"
    alert.informativeText =
      "A private unchanged copy will be added. Your authoritative masters and approved application documents will be preserved."
    alert.addButton(withTitle: "Import")
    alert.addButton(withTitle: "Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    Task {
      _ = await premium.save(
        "master-add", ["path": url.path, "kind": masterKind, "name": masterName, "confirmed": true])
      message = premium.error
    }
  }
}
struct PracticePlan: Decodable {
  struct Exercise: Decodable, Identifiable {
    var title: String
    var evidence: String
    var prompt: String
    var candidate: String
    var id: String { title }
  }
  var schedule: [WorkspaceEvent]
  var checklist: [String]
  var completed: [String]
  var exercises: [Exercise]
  var notes: String
}
struct InterviewPreparationPanel: View {
  var job: Job
  @State private var plan: PracticePlan?
  @State private var completed = Set<String>()
  @State private var message = ""
  var body: some View {
    PremiumPanel {
      VStack(alignment: .leading, spacing: 12) {
        Text("Role-specific preparation plan").font(.headline)
        if let plan {
          Text(plan.notes).font(.caption).foregroundStyle(Theme.muted)
          Text("Interview and assessment schedule").font(.system(size: 12, weight: .semibold))
          if plan.schedule.isEmpty {
            Text("No confirmed interview or assessment time saved for this role.").font(.caption)
              .foregroundStyle(Theme.muted)
          }
          ForEach(plan.schedule) { event in Text(event.title + " · " + event.start).font(.caption) }
          Button("Open application calendar") { workspaceNavigate(.deadlines) }
          ForEach(plan.checklist, id: \.self) { task in
            Toggle(
              task,
              isOn: Binding(
                get: { completed.contains(task) },
                set: { on in if on { completed.insert(task) } else { completed.remove(task) } })
            ).toggleStyle(.checkbox)
          }
          Button("Save preparation checklist") {
            Task {
              let r = await premiumRun(
                "interview-plan-save",
                ["jobId": job.id, "completed": Array(completed), "confirmed": true])
              message =
                (try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8)))?.message
                ?? r.out
            }
          }
          ForEach(plan.exercises) { exercise in
            DisclosureGroup(exercise.title) {
              Text(exercise.prompt)
              Text("Employer evidence: " + exercise.evidence).font(.caption).textSelection(.enabled)
              Text("Candidate evidence: " + exercise.candidate).font(.caption).textSelection(
                .enabled)
            }
          }
        }
        Text(message).font(.caption)
      }
    }.task(id: job.id) {
      let r = await premiumRun("interview-plan", ["jobId": job.id])
      if r.code == 0, let p = try? JSONDecoder().decode(PracticePlan.self, from: Data(r.out.utf8)) {
        plan = p
        completed = Set(p.completed)
      }
    }
  }
}
struct SkillDevelopmentView: View {
  var data: AppData
  @StateObject private var premium = PremiumStore()
  @State private var skill = ""
  @State private var status = "Planned"
  @State private var evidence = ""
  var body: some View {
    PremiumPanel {
      VStack(alignment: .leading, spacing: 12) {
        Text("Skill development progress").font(.headline)
        Text(
          "Self-reported milestones never change verified qualifications or invent proficiency percentages."
        ).font(.caption).foregroundStyle(Theme.muted)
        Picker("Skill", selection: $skill) {
          Text("Choose…").tag("")
          ForEach(data.center?.skills.rows ?? []) { r in Text(r.label).tag(r.label) }
        }
        Picker("Milestone", selection: $status) {
          ForEach(["Planned", "Learning", "Practicing", "Completed"], id: \.self) { Text($0) }
        }
        TextField(
          "Evidence / completed exercise / learning objective", text: $evidence, axis: .vertical)
        Button("Confirm progress") {
          Task {
            _ = await premium.save(
              "skill-save",
              ["skill": skill, "status": status, "evidence": evidence, "confirmed": true])
          }
        }.disabled(skill.isEmpty)
        ForEach(premium.data?.progress ?? []) { p in
          Text(p.skill + " · " + p.status + " · " + p.evidence).font(.caption)
        }
        Text(premium.error).font(.caption)
      }
    }.task { await premium.load() }
  }
}

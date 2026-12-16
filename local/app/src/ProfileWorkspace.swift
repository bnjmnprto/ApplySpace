import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ProfileWorkspace: View {
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var store: Store
  @State private var step = 0
  @State private var fields: [String: String] = [:]
  @State private var error = ""
  @State private var busy = false
  @State private var confirmed = false
  @State private var workplace = WorkplaceDraft()
  private let headings = [
    "Welcome & privacy", "Candidate profile", "Authoritative documents", "Education & experience",
    "Career targets", "Geography & compensation", "Optional integrations", "Review & finish",
  ]
  private func field(_ key: String, _ label: String) -> some View {
    TextField(label, text: Binding(get: { fields[key] ?? "" }, set: { fields[key] = $0 }))
      .textFieldStyle(.roundedBorder).accessibilityLabel(label)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        ApplySpaceLogo(size: 38)
        VStack(alignment: .leading) {
          Text("Your ApplySpace profile").font(.title2.bold())
          Text("Step \(step+1) of \(headings.count) · " + headings[step]).foregroundStyle(
            .secondary)
        }
        Spacer()
        Button("Close") { dismiss() }
      }
      ProgressView(value: Double(step + 1), total: Double(headings.count))
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          switch step {
          case 0:
            Text("Your entire job search. One space.").font(.title)
            Text(
              "Your profile and documents stay in a separate local workspace. Searches and email are On Demand by default. Optional AI services receive information only when you explicitly choose them. No telemetry is enabled."
            )
            Text(
              "Keep source facts truthful. Missing qualifications remain unknown; importing a document does not approve a tailored version."
            )
          case 1:
            field("name", "Full name")
            field("email", "Email (optional)")
            field("city", "City / location")
          case 2:
            Text(
              "Import authoritative source documents. PDF-only imports are preserved; faithful tailoring requires a matching DOCX and a working renderer."
            ).foregroundStyle(.secondary)
            importer("resume", "Résumé")
            importer("cover", "Cover letter (optional)")
          case 3:
            Picker(
              "Current enrollment",
              selection: Binding(
                get: { fields["enrollment"] ?? "" }, set: { fields["enrollment"] = $0 })
            ) {
              Text("Unknown / not specified").tag("")
              Text("Undergraduate").tag("undergraduate")
              Text("Master student").tag("masters")
              Text("Research doctoral student").tag("doctoral")
            }
            field("education", "Education (verified facts)")
            field("graduation", "Expected graduation YYYY-MM (optional)")
            Picker(
              "Completed degree level",
              selection: Binding(get: { fields["degree"] ?? "" }, set: { fields["degree"] = $0 })
            ) {
              Text("Unknown / still studying").tag("")
              Text("Bachelor").tag("bachelor")
              Text("Master").tag("master")
              Text("Research doctorate (PhD)").tag("doctoral")
            }
            field("experience", "Employment / projects (verified facts)")
            field("years", "Verified professional years (blank if unknown)")
            Text("Independent projects do not count as professional employment tenure.").font(
              .caption)
          case 4:
            field("roles", "Target role titles, comma separated")
            field("industries", "Target industries, comma separated")
            field("skills", "Reviewed technical skills, comma separated")
            field("partialSkills", "Partially demonstrated skills (optional)")
            field("missingSkills", "Qualifications explicitly not held (optional)")
            Text("Candidate Match Analysis weights · must total 100%").font(.caption)
            HStack { field("weightSkills", "Technical skills (35)");field("weightEducation", "Education (20)") }
            HStack { field("weightExperience", "Experience (20)");field("weightIndustry", "Industry (15)") }
            field("weightObjectives", "Career objectives (10)")
            let total=["weightSkills","weightEducation","weightExperience","weightIndustry","weightObjectives"].reduce(0.0){$0+(Double(fields[$1] ?? "") ?? 0)}
            Text(String(format:"Total: %.1f%% · must equal 100%%",total)).font(.caption).foregroundStyle(abs(total-100)<0.00001 ? Color.green:Color.orange)
            Button("Use default 35 / 20 / 20 / 15 / 10 weights"){for (key,value) in ["weightSkills":"35","weightEducation":"20","weightExperience":"20","weightIndustry":"15","weightObjectives":"10"]{fields[key]=value}}

            Text(
              "These reviewed skills feed the supplementary matching explorer. Original résumé content is never inferred from a job posting."
            ).foregroundStyle(.secondary)
          case 5:
            WorkplacePreferenceEditor(draft:$workplace)
            field("compensation", "Compensation preferences (include currency and period)")
          case 6:
            Text("Email and AI setup are optional.").font(.headline)
            Text(
              "Use Email → Add account for read-only email authorization. Use Settings → AI provider for available subscription CLIs or a local Ollama model. Provider registration, installed runtimes and usage limits still apply. This wizard does not connect an account, run inference or start a search."
            )
            Text("Search operating mode: On Demand. Change it explicitly in Settings if desired.")
          default:
            ForEach(
              [
                "name", "email", "city", "state", "graduation", "degree", "years", "skills",
                "roles", "industries", "compensation", "resume", "cover",
              ], id: \.self
            ) { key in
              if let value = fields[key], !value.isEmpty {
                HStack(alignment: .top) {
                  Text(key.capitalized).frame(width: 110, alignment: .leading)
                  Text(value).textSelection(.enabled)
                }
              }
            }
            Toggle(
              "I reviewed these facts and authorize saving this profile locally", isOn: $confirmed)
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      if !error.isEmpty { Text(error).foregroundStyle(Color.orange) }
      HStack {
        Button("Back") { step = max(0, step - 1) }.disabled(step == 0 || busy)
        Spacer()
        if step < headings.count - 1 {
          Button("Continue") { step += 1 }.buttonStyle(.borderedProminent)
        } else {
          Button(busy ? "Saving…" : "Save reviewed profile") { Task { await save() } }.buttonStyle(
            .borderedProminent
          ).disabled(!confirmed || busy)
        }
      }
    }.padding(28).frame(width: 690, height: 620).background(Theme.background).task {
      let r = await runNode(["local/tools/profile-action.mjs", "read"])
      if let raw = r.out.data(using: .utf8),
        let value = try? JSONDecoder().decode([String: String].self, from: raw)
      {
        fields = value
        if let raw=value["workplaceJSON"]?.data(using:.utf8),let wire=try? JSONDecoder().decode(WorkplacePreferencesWire.self,from:raw){workplace=WorkplaceDraft(wire)}
      }
    }
  }
  private func importer(_ key: String, _ label: String) -> some View {
    HStack {
      Text(label)
      Spacer()
      Text((fields[key] ?? "No new import selected") as String).lineLimit(1).truncationMode(.middle)
      Button("Choose PDF / DOCX") {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.pdf, .init(filenameExtension: "docx")!]
        p.allowsMultipleSelection = false
        if p.runModal() == .OK { fields[key] = p.url?.path }
      }
    }
  }
  @MainActor private func save() async {
    busy = true
    defer { busy = false }
    do {
      var input: [String: Any] = fields
      input["confirmed"] = confirmed
      input["workplaceJSON"] = String(data:try JSONSerialization.data(withJSONObject:workplace.payload()),encoding:.utf8)
      let runner = MailProcessRunner()
      guard let node = nodePath() else { throw MailFailure(message: "Node runtime missing") }
      let r = try await runner.run(
        executable: node, args: [careerOpsRoot + "/local/tools/profile-action.mjs", "save"],
        input: try JSONSerialization.data(withJSONObject: input), root: careerOpsRoot, timeout: 20)
      let result = try JSONDecoder().decode(ActionResult.self, from: r.output)
      if result.ok {
        await store.regenerate()
        dismiss()
      } else {
        error = result.message
      }
    } catch {
      self.error =
        "Profile could not be saved. Existing configuration was preserved. "
        + error.localizedDescription
    }
  }
}

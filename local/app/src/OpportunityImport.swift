import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ImportPreviewRow: Decodable, Identifiable {
  var id: String
  var company: String
  var title: String
  var description: String
  var url: String
  var location: String
  var category: String
  var duplicate: Bool
  var warnings: [String]
  var canSave: Bool
}
struct ImportPreview: Decodable { var rows: [ImportPreviewRow] }
struct PostingImport: Decodable {
  var company: String
  var title: String
  var description: String
  var url: String
  var location: String
}
struct OpportunityImportView: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) private var dismiss
  @State private var format = "Posting"
  @State private var company = ""
  @State private var title = ""
  @State private var url = ""
  @State private var location = ""
  @State private var description = ""
  @State private var csv = ""
  @State private var preview: [ImportPreviewRow] = []
  @State private var selected = Set<String>()
  @State private var confirmed = false
  @State private var busy = false
  @State private var message = ""
  private var canonicalCSV: String {
    format == "CSV"
      ? csv
      : (["company", "title", "url", "location", "description"].joined(separator: ",") + "\n"
        + [company, title, url, location, description].map {
          "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ","))
  }
  func review() {
    busy = true
    let input: [String: Any] = ["format": "csv", "text": canonicalCSV]
    Task {
      let r = await premiumRun("import-preview", input)
      busy = false
      if r.code == 0, let p = try? JSONDecoder().decode(ImportPreview.self, from: Data(r.out.utf8))
      {
        preview = p.rows
        selected = Set(p.rows.filter(\.canSave).map(\.id))
        confirmed = false
        message =
          "Review each row. Imports do not imply employer verification, evaluations or applications."
      } else {
        message =
          (try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8)))?.message ?? r.out
      }
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Import opportunities").font(.title2.bold())
        Spacer()
        if busy { ProgressView().controlSize(.small) }
        Button("Done") { dismiss() }
      }
      Picker("Input", selection: $format) {
        Text("Employer URL / pasted description").tag("Posting")
        Text("CSV / tracker export").tag("CSV")
      }.pickerStyle(.segmented)
      ScrollView {
        VStack(alignment: .leading, spacing: 11) {
          if format == "Posting" {
            HStack {
              TextField("Employer posting URL", text: $url)
              Button("Read public posting") {
                busy = true
                Task {
                  let r = await premiumRun("import-fetch", ["url": url])
                  busy = false
                  if r.code == 0,
                    let p = try? JSONDecoder().decode(PostingImport.self, from: Data(r.out.utf8))
                  {
                    company = p.company
                    title = p.title
                    description = p.description
                    location = p.location
                    preview = []
                  } else {
                    message =
                      (try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8)))?
                      .message ?? r.out
                  }
                }
              }.disabled(ApplySpaceWorkspace.demo || busy || url.isEmpty)
            }
            HStack {
              TextField("Employer", text: $company)
              TextField("Role title", text: $title)
            }
            TextField("Advertised location", text: $location)
            Text("Original employer description").font(.caption)
            TextEditor(text: $description).frame(height: 170).border(Theme.muted.opacity(0.3))
            Text(
              "Public structured JobPosting only; robots restrictions, authentication, challenges and redirects stop extraction. You can paste employer text instead. No browser session is reused."
            ).font(.caption).foregroundStyle(Theme.muted)
          } else {
            Button("Choose CSV / exported tracker…") {
              let panel = NSOpenPanel()
              panel.allowedContentTypes = [.commaSeparatedText, .plainText]
              if panel.runModal() == .OK, let file = panel.url {
                do {
                  let bytes = try Data(contentsOf: file)
                  guard bytes.count <= 2_000_000 else {
                    message = "Choose a CSV under 2 MB"
                    return
                  }
                  csv = String(data: bytes, encoding: .utf8) ?? ""
                  preview = []
                } catch { message = error.localizedDescription }
              }
            }
            Text(
              "Headers: company/employer, title/role/position, url/link, location, description. Status columns never mark an import submitted; record confirmed outcomes through Application Center."
            ).font(.caption).foregroundStyle(Theme.muted)
            TextEditor(text: $csv).font(.system(.body, design: .monospaced)).frame(height: 170)
          }
          Button("Preview & detect duplicates") { review() }.disabled(busy)
          ForEach(preview) { r in
            HStack(alignment: .top) {
              Toggle(
                "",
                isOn: Binding(
                  get: { selected.contains(r.id) },
                  set: { on in if on { selected.insert(r.id) } else { selected.remove(r.id) } })
              ).labelsHidden().disabled(!r.canSave)
              VStack(alignment: .leading, spacing: 5) {
                Text(r.company + " · " + r.title).bold()
                Text(r.location + " · " + r.category).font(.caption)
                Text(r.url).font(.caption).foregroundStyle(Theme.muted)
                Text(r.description).lineLimit(4).font(.caption)
                if r.duplicate {
                  Text("Duplicate · will not be imported").foregroundStyle(Theme.warning)
                }
                ForEach(r.warnings, id: \.self) {
                  Text($0).font(.caption).foregroundStyle(Theme.warning)
                }
              }
            }.padding(12).background(Theme.card, in: RoundedRectangle(cornerRadius: 8))
          }
        }.textFieldStyle(.roundedBorder)
      }
      Text(message).font(.caption).foregroundStyle(Theme.muted)
      Toggle("I reviewed the exact imported employer facts and selected rows", isOn: $confirmed)
        .toggleStyle(.checkbox)
      Button("Save selected opportunities") {
        busy = true
        Task {
          let r = await premiumRun(
            "import-save", ["csv": canonicalCSV, "ids": Array(selected), "confirmed": confirmed])
          busy = false
          message =
            (try? JSONDecoder().decode(ActionResult.self, from: Data(r.out.utf8)))?.message ?? r.out
          if r.code == 0 {
            preview = []
            selected = []
            confirmed = false
            await store.regenerate()
          }
        }
      }.buttonStyle(.borderedProminent).disabled(
        !confirmed || selected.isEmpty || busy || preview.isEmpty)
    }.padding(22).frame(width: 800, height: 730).background(Theme.background).onChange(
      of: canonicalCSV
    ) {
      preview = []
      confirmed = false
      selected = []
    }
  }
}

import AppKit
import Charts
import SwiftUI

struct MarketCount: Decodable, Identifiable {
  var label: String
  var count: Int
  var id: String { label }
}
struct MarketComponent: Decodable, Identifiable {
  var name: String
  var value: Double?
  var weight: Double
  var evidence: String
  var id: String { name }
}
struct SupplementalMatch: Decodable, Identifiable {
  var jobId: String
  var score: Int?
  var coverage: Int
  var matched: [String]
  var missing: [String]
  var components: [MarketComponent]
  var id: String { jobId }
}
struct MarketSalary: Decodable, Identifiable {
  var period: String
  var count: Int
  var min: Double
  var max: Double
  var midpoints: [Double]
  var id: String { period }
}
struct MarketWorkplaceSalary:Decodable,Identifiable{var arrangement:String;var period:String;var count:Int;var min:Double;var max:Double;var id:String{arrangement+period}}
struct MarketSnapshot: Decodable {
  var workplaces:[MarketCount]
  var internshipsByWorkplace:[MarketCount]
  var workplacesByIndustry:[MarketCount]
  var workplaceMonths:[MarketCount]
  var geographicActivity:[MarketCount]
  var compensationByWorkplace:[MarketWorkplaceSalary]
  var total: Int
  var unfilteredTotal: Int
  var skills: [MarketCount]
  var skillGaps: [MarketCount]
  var industries: [MarketCount]
  var employers: [MarketCount]
  var categories: [MarketCount]
  var remote: [MarketCount]
  var academic: [MarketCount]
  var months: [MarketCount]
  var salaryGroups: [MarketSalary]
  var payCoverage: Int
  var descriptionCoverage: Int
  var postingDateCoverage: Int
  var matchCoverage: [SupplementalMatch]
  var limitations: [String]
}
struct MarketWorkspace: View {
  var data: AppData
  @State private var snapshot: MarketSnapshot?
  @AppStorage("marketCategory",store:Theme.shared) private var category = "All"
  @AppStorage("workplaceFilters",store:Theme.shared) private var workplaceFilters=""
  @State private var industry = "All"
  @State private var remote = "All"
  @State private var after = ""
  @State private var before = ""
  @State private var error = ""
  @State private var selected = ""
  @State private var loading = false
  private var filters: String {
    let value:[String:Any] = [
      "category": category, "industry": industry, "remote": remote, "after": after,
      "before": before,"workplaces":workplaceFilters.split(separator:",").map(String.init),
    ]
    return String(
      data: (try? JSONSerialization.data(withJSONObject: value)) ?? Data(), encoding: .utf8) ?? "{}"
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          VStack(alignment: .leading, spacing: 6) {
            Text("Market intelligence").font(.system(size: 26, weight: .bold))
            Text("Observed saved postings · reproducible local analysis").foregroundStyle(
              .secondary)
          }
          Spacer()
          Button("Export CSV & JSON") { Task { await export() } }.disabled(snapshot == nil)
        }
        ViewThatFits(in: .horizontal) {
          HStack { controls }
          VStack(alignment: .leading) { controls }
        }
        WorkplaceFilter(selections:$workplaceFilters)
        HStack {
          TextField("Posted on/after YYYY-MM-DD", text: $after)
          TextField("Posted on/before YYYY-MM-DD", text: $before)
          Button("Apply cohort") { Task { await load() } }
        }.textFieldStyle(.roundedBorder)
        if loading { ProgressView("Computing local observations…") }
        if !error.isEmpty { Text(error).foregroundStyle(Color.orange) }
        if let s = snapshot {
          Text(
            "\(s.total) of \(s.unfilteredTotal) saved records · descriptions \(s.descriptionCoverage) · posting dates \(s.postingDateCoverage) · comparable USD pay \(s.payCoverage)"
          ).font(.callout).foregroundStyle(.secondary)
          LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 300), alignment: .top)], alignment: .leading,
            spacing: 16
          ) {
            plot("Workplace availability",s.workplaces)
            plot("Internship availability by workplace",s.internshipsByWorkplace)
            plot("Workplace by industry",s.workplacesByIndustry)
            plot("Geographic hiring observations",s.geographicActivity)
            plot("Posting month and workplace",s.workplaceMonths)
            plot("Requested technical skills", s.skills)
            plot("Skill gaps against reviewed matching profile", s.skillGaps)
            plot("Industry observations", s.industries)
            plot("Employer activity", s.employers)
            plot("Opportunity categories", s.categories)
            plot("Remote eligibility", s.remote)
            plot("Academic eligibility", s.academic)
            plot("Posting months", s.months)
          }
          Card {
            VStack(alignment: .leading, spacing: 10) {
              Text("Disclosed compensation").font(.headline)
              if s.salaryGroups.isEmpty {
                Text("No comparable USD hourly or annual observations in this cohort.")
              }
              ForEach(s.salaryGroups) { p in
                Text(
                  "\(p.period): \(p.count) records · observed endpoints \(p.min,specifier:"%.0f")–\(p.max,specifier:"%.0f")"
                )
                Chart(Array(p.midpoints.enumerated()), id: \.offset) { i, v in
                  PointMark(x: .value(p.period, v), y: .value("Observation", i + 1))
                }.frame(height: 100)
              }
              Text(
                "Advertised range midpoints; annual and hourly values are separate. No conversion or missing-pay imputation."
              ).font(.caption).foregroundStyle(.secondary)
            }
          }
          Card {
            VStack(alignment: .leading, spacing: 12) {
              Text("Explainable matching explorer").font(.headline)
              Text(
                "Supplementary evidence score, separate from saved fit evaluations and mandatory eligibility. Missing candidate facts remain unknown."
              ).foregroundStyle(.secondary)
              Picker("Opportunity", selection: $selected) {
                Text("Select an opportunity").tag("")
                ForEach(data.jobs) { j in Text(j.company + " · " + j.title).tag(j.id) }
              }
              if let match = s.matchCoverage.first(where: { $0.jobId == selected }) {
                Text(
                  "Evidence score \(match.score.map(String.init) ?? "unknown") / 100 · coverage \(match.coverage)%"
                ).font(.headline)
                ForEach(match.components) { c in
                  HStack {
                    Text(c.name.capitalized)
                    Spacer()
                    Text(c.value.map { String(format: "%.0f%%", $0 * 100) } ?? "Unknown")
                  }
                  Text(c.evidence).font(.caption).foregroundStyle(.secondary)
                }
                if let job=data.jobs.first(where:{$0.id==match.jobId}){CandidateMatchButton(job:job);WorkplaceBadge(job:job)}
                Text("Observed skills: " + match.matched.joined(separator: ", "))
                Text("Not documented in matching profile: " + match.missing.joined(separator: ", "))
                Text(
                  "Configure reviewed skills, roles, degree level and professional tenure in Profile settings. Lexical overlap is not semantic inference or a hiring probability."
                ).font(.caption)
              }
            }
          }
          Card{VStack(alignment:.leading,spacing:9){Text("Compensation by workplace").font(.headline);ForEach(s.compensationByWorkplace){p in Text("\(p.arrangement.capitalized) · \(p.period) · \(p.count) observations · USD \(Int(p.min))–\(Int(p.max))").font(.callout)};Text("Only advertised comparable USD periods. Missing pay and different currencies remain uncombined. Posting months show observed availability, not confirmed workplace transitions.").font(.caption).foregroundStyle(.secondary)}}
          Card {
            VStack(alignment: .leading, spacing: 8) {
              Text("Coverage and limitations").font(.headline)
              ForEach(s.limitations, id: \.self) { Text("• " + $0).font(.callout) }
            }
          }
        }
      }.padding(22)
    }.task { await load() }.onChange(of:workplaceFilters){Task{await load()}}
  }
  @ViewBuilder private var controls: some View {
    Picker("Category", selection: $category) {
      Text("All categories").tag("All")
      ForEach(Array(Set(data.jobs.map { $0.category ?? "Unspecified" })).sorted(), id: \.self) {
        Text($0).tag($0)
      }
    }
    Picker("Industry", selection: $industry) {
      Text("All industries").tag("All")
      ForEach(Array(Set(data.jobs.map { $0.industry ?? "Unknown" })).sorted(), id: \.self) {
        Text($0).tag($0)
      }
    }
    Picker("Geographic eligibility", selection: $remote) {
      ForEach(["All", "verified", "unverified", "ineligible", "unknown"], id: \.self) {
        Text($0.capitalized).tag($0)
      }
    }
  }
  private func plot(_ title: String, _ rows: [MarketCount]) -> some View {
    Card {
      VStack(alignment: .leading, spacing: 10) {
        Text(title).font(.headline)
        if rows.isEmpty {
          Text("Insufficient observed data.").foregroundStyle(.secondary)
        } else {
          Chart(Array(rows.prefix(10))) { r in
            BarMark(x: .value("Records", r.count), y: .value("Observation", r.label))
              .foregroundStyle(Theme.blue.gradient).cornerRadius(3)
          }.frame(height: 200)
        }
        Text("Unique records in selected cohort").font(.caption).foregroundStyle(.secondary)
      }
    }
  }
  @MainActor private func load() async {
    loading = true
    defer { loading = false }
    let r = await runNode(["local/tools/market-action.mjs", filters])
    if r.code == 0, let raw = r.out.data(using: .utf8),
      let value = try? JSONDecoder().decode(MarketSnapshot.self, from: raw)
    {
      snapshot = value
      error = ""
    } else {
      error = "Market analysis could not be loaded. Refresh local records and retry."
    }
  }
  @MainActor private func export() async {
    let r = await runNode(["local/tools/market-action.mjs", filters, "export"])
    if let raw = r.out.data(using: .utf8),
      let o = (try? JSONSerialization.jsonObject(with: raw)) as? [String: String],
      let path = o["path"]
    {
      NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    } else {
      error = "Export failed; no previous exports were changed."
    }
  }
}

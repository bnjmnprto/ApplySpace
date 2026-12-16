import SwiftUI
import Charts

/// Counts are derived from current records; no simulated conversion data.
struct ApplicationAnalytics: View {
    var data: AppData
    private var submitted: [Job] { data.jobs.filter { ["Applied", "Responded", "Assessment", "Interview", "Offer", "Hired", "Rejected"].contains($0.status) } }
    private var funnel: [(String, Int)] {
        data.analytics?.funnel.filter { $0.label != "Responded" }.map { ($0.label, $0.count) } ?? []
    }
    var body: some View {
        DisclosureGroup {
            HStack(alignment: .top, spacing: 14) {
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Application conversion funnel", subtitle: "Historical stages; see Analytics for details")
                        Chart(funnel, id: \.0) { name, count in
                            BarMark(x: .value("Records", count), y: .value("Stage", name)).foregroundStyle(Theme.blue.gradient).cornerRadius(3)
                        }.frame(height: 130)
                        if data.analytics?.submitted == 0 { Text("Conversion rates need confirmed submissions.").font(.system(size: 11)).foregroundStyle(.secondary) }
                        else {
                            Text("Interview stage: \(Int(data.analytics?.interviewRate ?? 0))% · Offer stage: \(Int(data.analytics?.offerRate ?? 0))% of submitted records")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Employment opportunities", subtitle: "Unique records, including screened opportunities")
                        let groups = Dictionary(grouping: data.jobs.filter { !$0.archived }, by: { $0.category ?? "Unspecified" }).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
                        Chart(groups, id: \.0) { name, count in
                            BarMark(x: .value("Records", count), y: .value("Category", name)).foregroundStyle(Theme.purple.gradient).cornerRadius(3)
                        }.frame(height: 130)
                        Text("Unknown employment types stay unspecified.").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }.padding(.top, 10)
        } label: { Text("Application analytics").font(.system(size: 13, weight: .semibold)) }
    }
}

struct AdvancedAnalyticsView: View {
    var data: AppData
    private func percent(_ value: Double?) -> String { value.map { String(format: "%.1f%%", $0) } ?? "—" }
    var body: some View {
        ScrollView {
            if let a = data.analytics {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Application analytics").font(.system(size: 25, weight: .bold))
                    Text("Historical outcomes, source effectiveness and opportunity intelligence").font(.system(size: 12)).foregroundStyle(.secondary)
                    HStack(spacing: 14) {
                        metric("Response rate", percent(a.responseRate), "\(a.responded) of \(a.submitted) submissions")
                        metric("Interview rate", percent(a.interviewRate), "\(a.interviews) reached interview")
                        metric("Offer rate", percent(a.offerRate), "\(a.offers) reached offer")
                        metric("Median response", a.medianResponseDays.map { String(format: "%.1f days", $0) } ?? "—", "\(a.responseDateCoverage) with known dates")
                    }
                    HStack(alignment: .top, spacing: 14) {
                        Card { VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Application funnel", subtitle: "Historical stages, including later rejections")
                            Chart(a.funnel) { row in BarMark(x: .value("Records", row.count), y: .value("Stage", row.label)).foregroundStyle(Theme.blue.gradient).cornerRadius(3) }.frame(height: 190)
                            if a.submitted == 0 { Text("No confirmed submissions yet. Rates will appear after you record outcomes.").font(.system(size: 11)).foregroundStyle(.secondary) }
                        } }
                        Card { VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Disclosed compensation", subtitle: "Median of advertised range midpoints")
                            ForEach(a.compensation) { c in HStack { Text(c.label); Spacer(); Text(c.median.map { String(format: "$%.0f", $0) } ?? "—").bold(); Text("\(c.count) records").foregroundStyle(.secondary) } }
                            Text("Hourly and annual figures stay separate. Monthly, mixed-currency and ambiguous pay are excluded.").font(.system(size: 11)).foregroundStyle(.secondary)
                            Text("Source errors: \(a.sourceErrors) · see Automation for details").font(.system(size: 11)).foregroundStyle(.secondary)
                        } }
                    }
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(["USD / hour", "USD / year"], id: \.self) { period in
                            Card { VStack(alignment: .leading, spacing: 10) {
                                SectionHeader(title: "Compensation distribution", subtitle: period + " · advertised range midpoints")
                                Chart(a.compensationBins.filter { $0.period == period }) { b in BarMark(x: .value("Range", b.label), y: .value("Records", b.count)).foregroundStyle(Theme.purple.gradient).cornerRadius(3) }.frame(height: 135)
                            } }
                        }
                    }
                    Card { VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Employer response times", subtitle: "Median calendar days from recorded submission to first response")
                        let dated = a.employers.filter { $0.datedResponses > 0 }
                        if dated.isEmpty { Text("No employer has both a known submission date and a response date yet.").font(.system(size: 12)).foregroundStyle(.secondary) }
                        ForEach(dated) { row in HStack { Text(row.label); Spacer(); Text(String(format: "%.1f days · %d dated responses", row.medianResponseDays ?? 0, row.datedResponses)).monospacedDigit() }.font(.system(size: 12)) }
                    } }
                    groupTable("Source effectiveness", a.sources, subtitle: "Original discovery source; all records, including archived")
                    HStack(alignment: .top, spacing: 14) {
                        groupTable("Applications by industry", a.industries, subtitle: "Confirmed submissions")
                        groupTable("Applications by employer", a.employers, subtitle: "Confirmed submissions")
                    }
                    groupTable("Applications by opportunity type", a.categories, subtitle: "Internships, graduate programs and full-time roles")
                    HStack(alignment: .top, spacing: 14) {
                        counts("Skills in postings", a.skills, "\(a.jdCoverage) of \(a.totalRecords) records have full posting text")
                        counts("Evaluation gaps", a.gaps, "Source-backed report findings; wording may vary")
                    }
                    groupTable("Performance by qualification score", a.scoreBands ?? [], subtitle: "Qualification scores captured at candidate-confirmed submission; historical scores stay unknown")
                    groupTable("Performance by submitted résumé version", a.resumeVersions ?? [], subtitle: "Candidate-confirmed exact-file receipts only; older submissions remain unknown")
                    Text("Rejections: \(a.rejections ?? 0). Groups below 10 submissions are too small for reliable comparisons. Rates use recorded submissions as the denominator; no version is attributed from today's document selection.").font(.system(size:11)).foregroundStyle(.secondary)
                    Text(a.notes).font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
                }.padding(22)
            }
        }.navigationTitle("Analytics")
    }
    private func metric(_ title: String, _ value: String, _ detail: String) -> some View {
        Card { VStack(alignment: .leading, spacing: 8) { Text(title).font(.system(size: 12)).foregroundStyle(.secondary); Text(value).font(.system(size: 24, weight: .bold)).monospacedDigit(); Text(detail).font(.system(size: 10)).foregroundStyle(.secondary) }.frame(maxWidth: .infinity, alignment: .leading) }
    }
    private func groupTable(_ title: String, _ rows: [AnalyticsGroup], subtitle: String) -> some View {
        Card { VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: title, subtitle: subtitle)
            HStack { Text("Source / group"); Spacer(); Text("Records · Sent · Reply · Interview · Offer") }.font(.system(size: 10)).foregroundStyle(.secondary)
            if rows.isEmpty { Text("No confirmed submissions").font(.system(size: 12)).foregroundStyle(.secondary) }
            ForEach(Array(rows.prefix(16))) { r in HStack { Text(r.label).lineLimit(2); Spacer(); Text("\(r.total) · \(r.submitted) · \(r.responded) · \(r.interviews) · \(r.offers)").monospacedDigit() }.font(.system(size: 11)) }
        } }
    }
    private func counts(_ title: String, _ rows: [AnalyticsCount], _ subtitle: String) -> some View {
        Card { VStack(alignment: .leading, spacing: 10) { SectionHeader(title: title, subtitle: subtitle)
            if rows.isEmpty { Text("No findings yet").font(.system(size: 12)).foregroundStyle(.secondary) }
            ForEach(Array(rows.prefix(12))) { r in HStack { Text(r.label).lineLimit(3); Spacer(); Text("\(r.count)").monospacedDigit().foregroundStyle(Theme.purple) }.font(.system(size: 11)) }
        } }
    }
}

struct ProviderSettings: View {
    @EnvironmentObject var store: Store
    var data: AppData
    @State private var checking = false
    var body: some View {
        Card { VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("AI provider").font(.system(size: 14, weight: .semibold))
                Picker("Provider", selection: Binding(get: { data.providers?.selected ?? "claude" }, set: { p in Task { _ = await store.action(["provider", p]); await store.regenerate() } })) {
                    Text("Claude subscription").tag("claude"); Text("Codex / ChatGPT").tag("codex"); Text("Ollama · local").tag("ollama")
                }.labelsHidden().frame(width: 230)
                Spacer()
                Button(checking ? "Checking…" : "Check availability") { checking = true; Task { _ = await store.action(["providers"]); await store.regenerate(); checking = false } }.disabled(checking)
            }
            ForEach(data.providers?.providers ?? []) { p in
                VStack(alignment: .leading, spacing: 4) {
                    HStack { Circle().fill(p.available ? .green : .orange).frame(width: 6, height: 6); Text(p.name).fontWeight(.medium); Text(p.status.capitalized).foregroundStyle(.secondary); Spacer(); if let stamp = p.checkedAt { Text(Fmt.relative(stamp)).foregroundStyle(.secondary) } }.font(.system(size: 12))
                    Text(p.reason).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    if !p.rows.isEmpty { Text(p.rows.map { "\($0.label): \(Int($0.percent))%" }.joined(separator: " · ")).font(.system(size: 10)).foregroundStyle(.secondary) }
                    if p.id == "ollama", let models = p.models, !models.isEmpty {
                        Picker("Local model", selection: Binding(get: { p.model ?? models[0] }, set: { m in Task { _ = await store.action(["ollama-model", m]); await store.regenerate() } })) { ForEach(models, id: \.self) { Text($0).tag($0) } }.frame(maxWidth: 420)
                    }
                }
            }
            ForEach((data.tasks ?? []).filter { $0.status != "done" }) { task in
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(data.jobs.first(where: { $0.id == task.jobId })?.company ?? "Saved task") · \(task.kind) · \(task.status)").font(.system(size: 12, weight: .medium))
                        Text(task.error ?? task.step).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(3)
                    }
                    Spacer()
                    Button("Resume saved work") { Task { _ = await store.action([task.kind == "materials" ? "materials" : "evaluate-selected", task.jobId]); await store.regenerate() } }.disabled(task.status == "running")
                }
            }
            Button("Validate installed local model with screening fixtures") { Task { _ = await store.action(["validate-local"]); await store.regenerate() } }.disabled(data.automation?.workflow?.state == "running")
            if let v=data.providers?.localValidation { Text("\(v.model): \(v.correct)/\(v.total) screening fixtures · \(Fmt.short(v.checkedAt)). \(v.scope)").font(.system(size:11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true) }
            Text("Provider changes are explicit. Resume the paused workflow after selecting an available provider. No API keys, model downloads, cloud Ollama fallback, purchased resets or automatic paid credits.").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        } }
    }
}

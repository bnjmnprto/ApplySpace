import Charts
import SwiftUI

extension Notification.Name {
  static let applySpaceNavigate = Notification.Name("ApplySpaceNavigate")
  static let applySpacePalette = Notification.Name("ApplySpacePalette")
}
func workspaceNavigate(
  _ page: Page, population: String = "", priority: String = "All", job: String = ""
) {
  NotificationCenter.default.post(
    name: .applySpaceNavigate,
    object: ["page": page.rawValue, "population": population, "priority": priority, "job": job])
}
struct PremiumPanel<Content: View>: View {
  @ViewBuilder var content: Content
  var body: some View {
    content.padding(20).frame(maxWidth: .infinity, alignment: .leading).background(
      Theme.card, in: RoundedRectangle(cornerRadius: 13)
    ).overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.border))
  }
}
struct OverviewView: View {
  @EnvironmentObject var store: Store
  var data: AppData
  @Binding var page: Page
  @Binding var filter: JobFilter
  @Binding var selection: Job.ID?
  @AppStorage("dashboardStatisticsV1", store: Theme.shared) private var statistics = ""
  @AppStorage("dashboardWidgetsV1", store: Theme.shared) private var widgetOrder =
    "discovery,attention,pipeline,intelligence"
  @AppStorage("dashboardChartRange", store: Theme.shared) private var range = 7
  @AppStorage("dashboardChartTall", store: Theme.shared) private var tall = false
  @State private var customize = false
  private let standard = ["discovery", "attention", "pipeline", "intelligence"]
  private var widgets: [String] {
    widgetOrder.split(separator: ",").map(String.init).filter { standard.contains($0) }
  }
  private var metrics: [WorkspaceMetric] {
    WorkspaceMetric.decode(statistics, defaults: WorkspaceMetric.dashboardDefault)
  }
  private var active: [Job] { data.jobs.filter { $0.workflow?.active == true } }
  private var review: [Job] {
    data.jobs.filter { $0.workflow?.reviewQueue == true }.sorted {
      ($0.actionPriority?.rank ?? 0) > ($1.actionPriority?.rank ?? 0)
    }
  }
  var body: some View {
    GeometryReader { geometry in
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 17) {
            header.id("dashboard-top")
            if !metrics.isEmpty {
              LazyVGrid(
                columns: Array(
                  repeating: GridItem(.flexible(minimum: 130), spacing: 13),
                  count: geometry.size.width > 950 ? 4 : 2), spacing: 13
              ) { ForEach(metrics) { m in statistic(m) } }
            }
            LazyVGrid(
              columns: geometry.size.width > 950
                ? [
                  GridItem(.fixed((geometry.size.width - 69) * 0.6), spacing: 17, alignment: .top),
                  GridItem(.flexible(), spacing: 17, alignment: .top),
                ] : [GridItem(.flexible())], alignment: .leading, spacing: 17
            ) {
              ForEach(widgets, id: \.self) { id in
                widget(id).draggable(id).dropDestination(for: String.self) { items, _ in
                  guard let source = items.first, source != id,
                    let a = widgets.firstIndex(of: source), let b = widgets.firstIndex(of: id)
                  else { return false }
                  var n = widgets
                  n.swapAt(a, b)
                  widgetOrder = n.joined(separator: ",")
                  return true
                }
              }
            }
            DisclosureGroup("Additional analytics and saved workspace tools") {
              WrappingControls {
                ForEach(
                  [Page.analytics, .skills, .market, .intelligence, .documents, .automation],
                  id: \.self
                ) { destination in Button(destination.rawValue) { page = destination } }
              }
              LegacyOverviewView(data: data, page: $page, filter: $filter, selection: $selection)
                .frame(height: 650)
            }.font(.system(size: 11)).foregroundStyle(Theme.muted)
            Text("ApplySpace · Your entire job search. One space.").font(.system(size: 10))
              .foregroundStyle(Theme.muted)
          }.padding(26).id("overview-content")
        }.onReceive(NotificationCenter.default.publisher(for: SnapshotCapture.scrollNotification)) {
          n in if let target = n.object as? String { proxy.scrollTo(target, anchor: .top) }
        }
      }
    }
    .sheet(isPresented: $customize) { customization }
  }
  private var header: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .center) {
        heading
        Spacer()
        headerActions
      }
      VStack(alignment: .leading, spacing: 12) {
        heading
        headerActions
      }
    }
  }
  private var heading: some View {
    VStack(alignment: .leading, spacing: 7) {
      Text("OVERVIEW").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.blue)
      Text("Career overview").font(.system(size: 34, weight: .semibold)).tracking(-1)
      Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day().year())).font(
        .system(size: 12)
      ).foregroundStyle(Theme.muted)
    }
  }
  private var headerActions: some View {
    HStack(spacing: 9) {
      if ApplySpaceWorkspace.demo {
        Text("DEMO").font(.caption.bold()).padding(9).background(
          Theme.card, in: RoundedRectangle(cornerRadius: 7))
      }
      Button {
        NotificationCenter.default.post(name: .applySpacePalette, object: nil)
      } label: {
        HStack(spacing: 16) {
          Text("Search")
          Text("⌘ K").foregroundStyle(Theme.muted)
        }
      }
      Button("Customize") { customize = true }
    }.buttonStyle(.bordered).controlSize(.large).font(.system(size: 11, weight: .semibold))
  }
  private func statistic(_ m: WorkspaceMetric) -> some View {
    Button {
      openMetric(m)
    } label: {
      PremiumPanel {
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Text(m.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.muted)
            Spacer()
            Image(systemName: m.symbol).foregroundStyle(m.tint)
          }
          Text(m.count(data).formatted()).font(.system(size: 36, weight: .semibold)).tracking(-1)
          Text(
            m == .saved
              ? "\(data.count("active")) active opportunities"
              : m == .strong
                ? "Saved score of at least 4.0 / 5"
                : m == .submitted
                  ? "Recorded application history"
                  : m == .interviews ? "Confirmed Interview stage" : m.detail(data)
          ).font(.system(size: 10)).foregroundStyle(Theme.muted).lineLimit(2)
        }.frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
      }
    }.buttonStyle(.plain).help(m.detail(data))
  }
  private func openMetric(_ m: WorkspaceMetric) {
    if m == .documents {
      page = .documents
    } else {
      filter = JobFilter(status: "All", showArchived: true)
      filter.population = m.population
      page = m == .internships ? .internships : .jobs
    }
  }
  @ViewBuilder private func widget(_ id: String) -> some View {
    switch id {
    case "discovery": discovery.id("dashboard-charts")
    case "attention": attention.id("next-move")
    case "pipeline": pipeline.id("application-pipeline")
    default: career
    }
  }
  private var discoveries: [DayCount] { Array(data.charts.discoveriesByDay.suffix(range)) }
  private var discovery: some View {
    PremiumPanel {
      VStack(alignment: .leading, spacing: 13) {
        ViewThatFits(in: .horizontal) {
          HStack {
            panelTitle("Discovery activity", "New opportunities saved per day")
            Spacer()
            ranges
          }
          VStack(alignment: .leading) {
            panelTitle("Discovery activity", "New opportunities saved per day")
            ranges
          }
        }
        if discoveries.contains(where: { $0.count > 0 }) {
          Chart(discoveries) { d in
            AreaMark(x: .value("Date", Fmt.date(d.date) ?? Date()), y: .value("New", d.count))
              .foregroundStyle(Theme.blue.opacity(0.13))
            LineMark(x: .value("Date", Fmt.date(d.date) ?? Date()), y: .value("New", d.count))
              .foregroundStyle(Theme.blue).lineStyle(StrokeStyle(lineWidth: 1.5))
            PointMark(x: .value("Date", Fmt.date(d.date) ?? Date()), y: .value("New", d.count))
              .foregroundStyle(Theme.blue).symbolSize(22)
          }.chartYScale(domain: 0...max(1, (discoveries.map(\.count).max() ?? 0) + 1)).chartYAxis {
            AxisMarks(position: .leading) {
              AxisGridLine(stroke: StrokeStyle(dash: [4, 5]))
              AxisValueLabel()
            }
          }.chartXAxis {
            AxisMarks(values: .automatic(desiredCount: range == 7 ? 7 : 5)) {
              AxisValueLabel(
                format: range == 7
                  ? .dateTime.weekday(.abbreviated) : .dateTime.month(.abbreviated).day())
            }
          }.chartOverlay { p in
            GeometryReader { g in
              Color.clear.onContinuousHover { phase in
                switch phase {
                case .active(let point):
                  if let frame = p.plotFrame,
                    let date: Date = p.value(atX: point.x - g[frame].origin.x)
                  {
                    hoverDay = discoveries.min {
                      abs((Fmt.date($0.date) ?? .distantPast).timeIntervalSince(date))
                        < abs((Fmt.date($1.date) ?? .distantPast).timeIntervalSince(date))
                    }
                  }
                case .ended: hoverDay = nil
                }
              }
            }
          }.frame(height: tall ? 230 : 178)
        } else {
          ContentUnavailableView(
            "No discovery history in this period", systemImage: "chart.xyaxis.line",
            description: Text("Run Search when ready. Missing dates are not fabricated.")
          ).frame(height: tall ? 230 : 178)
        }
        HStack {
          Label(
            hoverDay.map { "\($0.date) · \($0.count) opportunities" } ?? "New opportunities",
            systemImage: "circle.fill")
          Spacer()
          Text("Saved discovery dates · all arrangements")
        }.font(.system(size: 9)).foregroundStyle(Theme.muted)
      }.frame(height: 270, alignment: .top)
    }
  }
  @State private var hoverDay: DayCount?
  private var ranges: some View {
    Picker("History", selection: $range) {
      ForEach([7, 30, 90], id: \.self) { Text("\($0) days").tag($0) }
    }.pickerStyle(.segmented).labelsHidden().frame(width: 170)
  }
  private var attention: some View {
    PremiumPanel {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text("Needs your attention").font(.system(size: 19, weight: .semibold))
          Spacer()
          Button("View queue ›") { workspaceNavigate(.reviewQueue) }.buttonStyle(.plain)
            .foregroundStyle(
              Theme.blue)
        }
        if let j = review.first {
          Button {
            selection = j.id
            filter = JobFilter(status: "All")
            filter.text = j.title
            page = .jobs
          } label: {
            VStack(alignment: .leading, spacing: 11) {
              HStack {
                Text("RECOMMENDED NEXT ACTION").font(.system(size: 9, weight: .semibold))
                  .foregroundStyle(Theme.muted)
                Spacer()
                PriorityBadge(priority: j.actionPriority, compact: true)
              }
              Text(j.title).font(.system(size: 15, weight: .semibold)).lineLimit(2)
              Text(
                j.company + " · "
                  + (j.score.map { String(format: "%.1f / 5 saved match", $0) }
                    ?? "Evaluation pending")
              ).font(.system(size: 11)).foregroundStyle(Theme.muted)
              Text((j.actionPriority?.nextAction ?? "Review opportunity") + " ›").font(
                .system(size: 12, weight: .medium)
              ).foregroundStyle(j.actionPriority?.tint ?? Theme.blue)
            }.padding(14).background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10))
              .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(j.actionPriority?.tint ?? Theme.blue).frame(
                  width: 3
                ).padding(.vertical, 10)
              }
          }.buttonStyle(.plain)
        } else {
          Text("No outstanding review tasks.").foregroundStyle(Theme.muted).frame(height: 112)
        }
        Text("Action priorities").font(.system(size: 11, weight: .semibold)).foregroundStyle(
          Theme.muted)
        HStack {
          ForEach(PriorityTone.all) { tone in
            Button {
              workspaceNavigate(.reviewQueue, priority: tone.level)
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                Text("\(data.reviewPriorityCounts[tone.level,default:0])").font(
                  .system(size: 25, weight: .semibold)
                ).foregroundStyle(tone.color)
                HStack(spacing: 4) {
                  Circle().fill(tone.color).frame(width: 5, height: 5)
                  Text(tone.label).foregroundStyle(Theme.muted)
                }.font(.system(size: 9))
              }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain)
          }
        }
        Divider()
        Button("Review urgent tasks →") { workspaceNavigate(.reviewQueue, priority: "critical") }
          .buttonStyle(.plain).foregroundStyle(Theme.blue).font(
            .system(size: 11, weight: .semibold))
      }.frame(height: 270, alignment: .top)
    }
  }
  private var pipeline: some View {
    PremiumPanel {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          panelTitle("Application pipeline", "Active opportunities by current stage")
          Spacer()
          Button("Open application center ›") { workspaceNavigate(.applications) }.buttonStyle(
            .plain
          ).font(
            .system(size: 10)
          ).foregroundStyle(Theme.blue)
        }
        let stages = data.workflowIntelligence?.pipeline ?? []
        let maximum = max(1, stages.map(\.count).max() ?? 1)
        ForEach(Array(stages.enumerated()), id: \.element.id) { i, p in
          Button {
            workspaceNavigate(.applications, population: p.id)
          } label: {
            HStack(spacing: 12) {
              Text(p.label).font(.system(size: 11)).foregroundStyle(Theme.muted).frame(
                width: 95, alignment: .leading)
              GeometryReader { g in
                Capsule().fill(Theme.elevated).overlay(alignment: .leading) {
                  Capsule().fill(
                    [
                      Theme.blue, Theme.purple, Theme.warning, Theme.warning, Color.cyan,
                      Theme.purple, Theme.success,
                    ][min(i, 6)]
                  ).frame(width: g.size.width * Double(p.count) / Double(maximum))
                }
              }.frame(height: 9)
              Text("\(p.count)").font(.system(size: 12, weight: .semibold)).monospacedDigit().frame(
                width: 30, alignment: .trailing)
            }
          }.buttonStyle(.plain).help(p.definition)
        }
      }.frame(minHeight: 230, alignment: .top)
    }
  }
  private var career: some View {
    PremiumPanel {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          panelTitle("Career intelligence", "Your current opportunity landscape")
          Spacer()
          Button("Explore insights ›") { page = .intelligence }.buttonStyle(.plain).font(
            .system(size: 10)
          ).foregroundStyle(Theme.blue)
        }
        intelligenceRow("Active jobs", data.count("active-jobs"), "active-jobs")
        intelligenceRow("Active internships", data.count("internships"), "internships")
        intelligenceRow("Awaiting evaluation", data.count("pending"), "pending")
        intelligenceRow(
          "Deadlines in 7 days", data.count("deadlines-soon"), "deadlines-soon")
        intelligenceRow("Follow-ups due", data.count("followups"), "followups")
        Text("Workplace eligibility").font(.system(size: 11, weight: .semibold)).foregroundStyle(
          Theme.blue)
        Text(
          "Eligibility and workplace preferences are assessed independently from professional fit."
        ).font(.system(size: 10)).foregroundStyle(Theme.muted)
      }.frame(minHeight: 230, alignment: .top)
    }
  }
  private func intelligenceRow(_ title: String, _ count: Int, _ population: String) -> some View {
    Button {
      filter = JobFilter(status: "All")
      if population == "deadline-soon" {
        filter.deadlineOnly = true
      } else {
        filter.population = population
      }
      page = .jobs
    } label: {
      HStack {
        Text(title).foregroundStyle(Theme.muted)
        Spacer()
        Text("\(count)").fontWeight(.semibold)
      }
    }.buttonStyle(.plain).font(.system(size: 12)).overlay(alignment: .bottom) {
      Divider().offset(y: 7)
    }
  }
  private func panelTitle(_ title: String, _ subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.system(size: 19, weight: .semibold))
      Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.muted)
    }
  }
  private var customization: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Customize Overview").font(.title2.bold())
        Spacer()
        Button("Done") { customize = false }
      }
      ScrollView {
        HStack(alignment: .top) {
          MetricChooser(raw: $statistics, defaults: WorkspaceMetric.dashboardDefault)
          VStack(alignment: .leading, spacing: 15) {
            Text("Dashboard widgets").font(.headline)
            ForEach(standard, id: \.self) { id in
              HStack {
                Toggle(
                  id.capitalized,
                  isOn: Binding(
                    get: { widgets.contains(id) },
                    set: { on in
                      var n = widgets
                      if on { n.append(id) } else { n.removeAll { $0 == id } }
                      widgetOrder = n.joined(separator: ",")
                    }))
                if let i = widgets.firstIndex(of: id) {
                  Button("↑") {
                    var n = widgets
                    n.swapAt(i, i - 1)
                    widgetOrder = n.joined(separator: ",")
                  }.disabled(i == 0)
                  Button("↓") {
                    var n = widgets
                    n.swapAt(i, i + 1)
                    widgetOrder = n.joined(separator: ",")
                  }.disabled(i == widgets.count - 1)
                }
              }
            }
            Toggle("Taller discovery chart", isOn: $tall)
            ranges
            Text(
              "Drag dashboard panels to swap positions. Compatible chart height and selected statistics persist across launches."
            ).font(.caption).foregroundStyle(Theme.muted)
            Button("Restore reference layout") {
              statistics = WorkspaceMetric.encode(WorkspaceMetric.dashboardDefault)
              widgetOrder = standard.joined(separator: ",")
              range = 7
              tall = false
            }
          }.padding(18)
        }
      }
    }.padding(22).frame(width: 680, height: 550).background(Theme.background)
  }
}

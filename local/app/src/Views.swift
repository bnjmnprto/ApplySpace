import SwiftUI
import Charts

enum Page: String, CaseIterable, Identifiable, Hashable {
    case overview = "Overview", jobs = "All Opportunities", internships = "Internships", applications = "Application Center", reviewQueue = "Review Queue", answers = "Answer Library", deadlines = "Application Calendar", skills = "Skills Intelligence", interviews = "Interview Center", analytics = "Analytics", intelligence = "Intelligence", documents = "Documents", automation = "Automation", activity = "Activity", email = "Email", market = "Market Intelligence", employers = "Employers"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .jobs: return "briefcase"
        case .internships: return "graduationcap"
        case .applications: return "paperplane"
        case .reviewQueue: return "tray.full"
        case .answers: return "text.book.closed"
        case .deadlines: return "calendar"
        case .skills: return "chart.bar.xaxis"
        case .interviews: return "person.wave.2"
        case .documents: return "doc.on.doc"
        case .intelligence: return "scope"
        case .analytics: return "chart.xyaxis.line"
        case .automation: return "gearshape.2"
        case .activity: return "clock.arrow.circlepath"
        case .email: return "envelope"
        case .market: return "chart.bar.doc.horizontal"
        case .employers:return "building.2"
        }
    }
}

struct JobFilter: Equatable, Codable {
    var population: String? = nil
    var category = "All Opportunities"
    var employer = ""
    var deadlineOnly = false
    var eligibility = "All"
    var start = ""
    var minPay = 0.0
    var postedAfter = ""
    var seniority = "All"
    var text = ""
    var status = "Active"
    var industry = "All"
    var remote = "All"
    var minScore = 0.0
    var followupsOnly = false
    var showArchived = false
    var freshOnly = false
}

// MARK: - Root

struct RootView: View {
    @EnvironmentObject var store: Store
    @State private var page: Page = CommandLine.arguments.contains("--email-setup") ? .email:.overview
    @State private var filter = SnapshotCapture.active ? JobFilter() : (Theme.shared.data(forKey: "filters").flatMap { try? JSONDecoder().decode(JobFilter.self, from: $0) } ?? JobFilter())
    @State private var selection: Job.ID?
    @State private var diagnosticMatch:Job?
    @State private var diagnosticWorkplace=false
    @State private var globalPalette=false
    @State private var importOpportunities=false
    @State private var centerPopulation:String?
    @State private var centerPriority="All"
    @State private var routeVersion=0

    var body: some View {
        NavigationSplitView {
            Sidebar(page: $page, filter: $filter)
                .navigationSplitViewColumnWidth(min:220,ideal:240,max:280)
        } detail: {
            Group {
                if let d = store.data {
                    switch page {
                    case .overview: OverviewView(data: d, page: $page, filter: $filter, selection: $selection)
                    case .jobs: JobsView(data: d, filter: $filter, selection: $selection, trackedOnly: false)
                    case .internships: JobsView(data: d, filter: $filter, selection: $selection, trackedOnly: false, internshipsOnly: true)
                    case .applications: ApplicationCenterView(data: d,initialPopulation:centerPopulation,initialPriority:centerPriority).id(routeVersion)
                    case .reviewQueue: ApplicationCenterView(data: d, initialPriority:centerPriority,queueOnly: true).id(routeVersion)
                    case .answers: AnswerLibraryView(data: d)
                    case .deadlines: UnifiedCalendarView(data:d)
                    case .skills: SkillsIntelligenceView(data: d)
                    case .interviews: ApplicationCenterView(data: d, interviewOnly: true)
                    case .documents: ResumeIntelligenceView(data:d)
                    case .analytics: AdvancedAnalyticsView(data: d)
                    case .market: MarketWorkspace(data:d)
                    case .employers:EmployerWorkspace(data:d)
                    case .intelligence: IntelligenceView(data: d)
                    case .automation: AutomationView(data: d)
                    case .activity: ActivityView(data: d)
                    case .email: EmailView(data: d)
                    }
                } else {
                    ContentUnavailableView("Loading ApplySpace data…", systemImage: "hourglass", description: Text(store.loadError ?? ""))
                }
            }
            .frame(minWidth: 640)
            .background(Theme.background)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if !SnapshotCapture.active,let target = Theme.shared.string(forKey: "navigateTo"), let p = Page(rawValue: target) { centerPopulation=nil;centerPriority="All";routeVersion+=1;page = p; filter = JobFilter(); Theme.shared.removeObject(forKey: "navigateTo") }
        }
        .onReceive(NotificationCenter.default.publisher(for:.applySpaceShowAutomation)){_ in page = .automation}
        .onChange(of: page) { selection = nil }
        .onReceive(NotificationCenter.default.publisher(for:SnapshotCapture.pageNotification)){n in if let raw=n.object as? String,let target=Page(rawValue:raw){page=target;selection=nil}}
        .onReceive(NotificationCenter.default.publisher(for:Notification.Name("ApplySpaceImport"))){_ in importOpportunities=true}
        .sheet(isPresented:$importOpportunities){OpportunityImportView()}
        .sheet(isPresented:$globalPalette){GlobalSearchPalette(data:store.data)}
        .onReceive(NotificationCenter.default.publisher(for:.applySpacePalette)){_ in globalPalette=true}
        .onReceive(NotificationCenter.default.publisher(for:.applySpaceNavigate)){n in if let r=n.object as? [String:String],let p=Page(rawValue:r["page"] ?? ""){centerPopulation=(r["population"] ?? "").isEmpty ? nil:r["population"];centerPriority=r["priority"] ?? "All";routeVersion+=1;page=p}}
        .sheet(item:$diagnosticMatch){CandidateMatchAnalysis(job:$0)}
        .sheet(isPresented:$diagnosticWorkplace){WorkplaceSettingsView()}
        .onReceive(NotificationCenter.default.publisher(for:SnapshotCapture.configurationNotification)){n in if SnapshotCapture.active,let c=n.object as? [String:String]{importOpportunities=c["import"]=="open";globalPalette=c["palette"]=="open";diagnosticMatch=c["candidateMatch"]=="open" ? store.data?.jobs.first(where:{$0.workflow?.active==true}):nil;diagnosticWorkplace=c["workplacePreferences"]=="open"}}
        .onChange(of: filter) { if !SnapshotCapture.active,let encoded = try? JSONEncoder().encode(filter) { Theme.shared.set(encoded, forKey: "filters") } }
        .background(Theme.background)
        .safeAreaInset(edge:.bottom){if ApplySpaceWorkspace.demo {Text("DEMO · Synthetic data · External networking and real account access disabled").font(.caption.bold()).padding(6).frame(maxWidth:.infinity).background(Theme.elevated)}}
        .overlay(alignment: .bottom) {
            if let t = store.toast { Toast(text: t).padding(.bottom, 18).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
    }
}

struct Sidebar: View {
    @EnvironmentObject var email:EmailCoordinator
    @EnvironmentObject var store:Store
    @Binding var page:Page
    @Binding var filter:JobFilter
    @AppStorage("industryFiltersExpanded",store:Theme.shared) private var industries=false
    private let groups:[(String,[Page])]=[("DISCOVER",[.overview,.jobs,.internships]),("APPLICATIONS",[.applications,.reviewQueue,.answers,.deadlines]),("INTELLIGENCE",[.skills,.interviews,.analytics,.market,.employers,.intelligence]),("WORKSPACE",[.documents,.automation,.activity,.email])]
    var body:some View {ScrollView {VStack(alignment:.leading,spacing:14){
        HStack(spacing:11){ApplySpaceLogo(size:33).padding(7).background(Theme.elevated,in:RoundedRectangle(cornerRadius:13)).overlay(RoundedRectangle(cornerRadius:13).strokeBorder(Theme.border));ApplySpaceWordmark()}.padding(.top,14).padding(.bottom,4)
        ForEach(groups,id:\.0){group in VStack(alignment:.leading,spacing:3){Text(group.0).font(.system(size:8,weight:.semibold)).tracking(1.7).foregroundStyle(Theme.muted).padding(.leading,13).padding(.bottom,3);ForEach(group.1){p in SidebarDestination(page:p,selected:page==p,count:badge(p)){filter=JobFilter();workspaceNavigate(p)}}}}
        DisclosureGroup(isExpanded:$industries){if let d=store.data{ForEach(d.charts.industryCounts.sorted{$0.value>$1.value},id:\.key){k,v in Button{filter=JobFilter(status:"All",industry:k);page = .jobs}label:{HStack{Text(k).lineLimit(2);Spacer();Text("\(v)").monospacedDigit().foregroundStyle(Theme.muted)}.font(.system(size:10)).padding(.vertical,5).padding(.leading,10)}.buttonStyle(.plain)}}}label:{Text("Industry filters").font(.system(size:11,weight:.medium)).foregroundStyle(.secondary)}.padding(.horizontal,9)
    }.padding(.horizontal,13).padding(.bottom,10)}.background(Theme.sidebar)
    .safeAreaInset(edge:.bottom){VStack(alignment:.leading,spacing:9){Rectangle().fill(Theme.border.opacity(0.7)).frame(height:1);HStack(spacing:7){Circle().fill(store.control.status=="Stopping" || store.control.status=="Error" ? Color.red:store.control.status=="Paused" ? Color.orange:Theme.blue).frame(width:6,height:6);Text(["Searching","Evaluating","Paused","Stopping","Error"].contains(store.control.status) ? store.control.status:store.data?.automation?.mode=="scheduled" ? "Scheduled workspace":store.data?.automation?.mode=="on-launch" ? "On Launch workspace":"On Demand workspace").font(.system(size:10,weight:.medium));Spacer();Image(systemName:"lock.shield").font(.system(size:11)).foregroundStyle(Theme.muted)};Text("Private & local  ·  Updated \(store.lastRefresh.formatted(date:.omitted,time:.shortened))").font(.system(size:9)).foregroundStyle(Theme.muted)}.padding(13).background(Theme.sidebar)}
    }
    private func badge(_ p:Page)->Int {guard let d=store.data else{return 0};switch p{case .jobs:return d.count("active");case .internships:return d.count("internships");case .reviewQueue:return d.count("review");case .email:return d.mail.pending.count+email.state.proposals.filter{$0.status=="pending"}.count;case .automation:return d.automation?.errors.count ?? 0;default:return 0}}

}
struct SidebarDestination:View {
    var page:Page;var selected:Bool;var count:Int;var action:()->Void
    @State private var hover=false
    var body:some View {Button(action:action){HStack(spacing:10){Image(systemName:page.symbol).font(.system(size:13,weight:selected ? .semibold:.regular)).frame(width:22,height:22).foregroundStyle(selected ? Theme.blue:Color.secondary);Text(page.rawValue).font(.system(size:12,weight:selected ? .semibold:.medium));Spacer(minLength:1);if count>0{Text("\(count)").font(.system(size:9,weight:.medium)).monospacedDigit().foregroundStyle(selected ? Theme.blue:Color.secondary).padding(.horizontal,6).padding(.vertical,3).background(Theme.background.opacity(0.7),in:RoundedRectangle(cornerRadius:5))}}.padding(.horizontal,11).padding(.vertical,4).foregroundStyle(selected ? Color.primary:Color.primary.opacity(0.78)).background(selected ? Theme.blue.opacity(0.10):hover ? Theme.elevated:Color.clear,in:RoundedRectangle(cornerRadius:8)).overlay(RoundedRectangle(cornerRadius:8).strokeBorder(selected ? Theme.blue.opacity(0.25):Color.clear)).overlay(alignment:.leading){if selected{RoundedRectangle(cornerRadius:2).fill(Theme.blue).frame(width:2,height:18).padding(.leading,1)}}.contentShape(RoundedRectangle(cornerRadius:8))}.buttonStyle(.plain).onHover{hover=$0}.animation(.easeOut(duration:0.12),value:hover)}
}

// MARK: - Overview

struct LegacyOverviewView: View {
    @EnvironmentObject var store: Store
    var data: AppData
    @Binding var page: Page
    @Binding var filter: JobFilter
    @Binding var selection: Job.ID?
    private let cols = Array(repeating:GridItem(.flexible(minimum:150),spacing:14),count:4)

    var body: some View {
        ScrollViewReader {proxy in ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header.id("dashboard-top")
                LazyVGrid(columns: cols, spacing: 14) {
                    let s = data.summary
                    SummaryCard(title: "Saved opportunities", value: s.discovered, symbol: "magnifyingglass", tint: .blue, caption: "\(data.count("active")) active · all saved records") { showPopulation("all") }
                    SummaryCard(title: "Evaluated opportunities", value: s.evaluated, symbol: "doc.text.magnifyingglass", tint: .indigo, caption: "full saved evaluations") { showPopulation("evaluated") }
                    SummaryCard(title: "Strong matches", value: s.strong, symbol: "star.fill", tint: .green, caption: "fit ≥ 4/5 · \(data.count("verified-strong")) remote verified") { showPopulation("strong") }
                    SummaryCard(title: "Applications submitted", value: s.submitted, symbol: "paperplane.fill", tint: .teal, caption: "recorded in tracker") { showPopulation("submitted-history") }
                    SummaryCard(title: "Interviews scheduled", value: s.interviews, symbol: "person.2.fill", tint: .orange, caption: "status Interview") { showPopulation("stage:Interviewing") }
                    SummaryCard(title: "Offers received", value: s.offers, symbol: "gift.fill", tint: .green, caption: "offer or hired") { showPopulation("stage:Offer received") }
                    SummaryCard(title: "Rejections", value: s.rejections, symbol: "xmark.circle", tint: .red, caption: "closed by employer") { showPopulation("stage:Rejected") }
                    SummaryCard(title: "Pending follow-ups", value: s.followups, symbol: "bell.badge", tint: .purple, caption: "due or overdue") { showPopulation("followups") }
                }
                WrappingControls(spacing:16) {
                    metric("Postings scanned", data.summary.scanned ?? 0) { page = .automation }
                    metric("Active internships", data.count("internships")) { showPopulation("internships") }
                    metric("Saved student roles", data.count("internships-all")) { showPopulation("internships-all") }
                    metric("Awaiting evaluation", data.summary.pendingReview) { showPopulation("pending") }
                    metric("Ready to apply", data.count("stage:Ready to apply")) { showPopulation("stage:Ready to apply") }
                    metric("Opportunities needing document review", data.count("documents")) { showPopulation("documents") }
                }.padding(.horizontal, 4)
                ApplicationPipeline(data:data,open:showPopulation).id("application-pipeline")
                DashboardActionPanel(data:data){page = .reviewQueue}.id("next-move")
                if let insights=data.intelligence { OpportunityPulse(snapshot:insights) { page = .intelligence } }

                HStack(alignment: .top, spacing: 14) {
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "New postings", subtitle: "Added to your queue per day, last 30 days")
                            Chart(data.charts.discoveriesByDay) { d in
                                BarMark(x: .value("Day", Fmt.date(d.date) ?? Date(), unit: .day), y: .value("New", d.count))
                                    .foregroundStyle(Color.blue.gradient)
                                    .cornerRadius(3)
                            }
                            .chartXScale(range: .plotDimension(padding: 20))
                            .chartXAxis { AxisMarks(values: .stride(by: .day, count: 7)) { value in AxisGridLine(); AxisValueLabel { if let date = value.as(Date.self) { Text(date.formatted(.dateTime.month(.abbreviated).day())).font(.system(size: 9)).fixedSize() } } } }
                            .frame(height: 134)
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Pipeline by status")
                            let items = data.charts.statusCounts.sorted { $0.value > $1.value }
                            HStack(spacing: 22) {
                                Chart(items, id: \.key) { k, v in
                                    SectorMark(angle: .value("Jobs", v), innerRadius: .ratio(0.63), angularInset: 1.5)
                                        .foregroundStyle(Palette.status(k)).cornerRadius(3)
                                }.frame(width: 142, height: 142)
                                VStack(alignment: .leading, spacing: 11) {
                                    ForEach(items, id: \.key) { k, v in
                                        Button { go(k) } label: {
                                            HStack(spacing: 8) { Circle().fill(Palette.status(k)).frame(width: 8, height: 8); Text(k); Spacer(); Text("\(v)").monospacedDigit().foregroundStyle(.secondary) }
                                                .font(.system(size: 11))
                                        }.buttonStyle(.plain)
                                    }
                                }.frame(maxWidth: .infinity)
                            }.frame(height: 154)
                        }
                    }.frame(maxWidth: .infinity)
                }.id("dashboard-charts")

                HStack(alignment: .top, spacing: 14) {
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Match score distribution", subtitle: "Evaluated jobs, 1–5 scale")
                            Chart(data.charts.scoreBins) { b in
                                BarMark(x: .value("Score", "\(b.label)–\(String(format: "%.1f", (b.label == "4.5" ? 5.0 : (Double(b.label) ?? 0) + 0.4)))"), y: .value("Jobs", b.count))
                                    .foregroundStyle(Palette.score(Double(b.label)).gradient).cornerRadius(3)
                            }
                            .frame(height: 132)
                        }
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Jobs by industry")
                            let items = data.charts.industryCounts.sorted { $0.value > $1.value }
                            let top = Double(items.first?.value ?? 1)
                            VStack(spacing: 9) {
                                ForEach(items, id: \.key) { k, v in
                                    Button { filter = JobFilter(status: "All", industry: k); page = .jobs } label: {
                                        HStack(spacing: 10) {
                                            Text(k).font(.system(size: 11)).frame(width: 150, alignment: .leading).lineLimit(1)
                                            GeometryReader { g in
                                                Capsule().fill(Color.indigo.gradient).frame(width: max(6, g.size.width * Double(v) / top), height: 9)
                                                    .frame(maxHeight: .infinity)
                                            }
                                            .frame(height: 14)
                                            Text("\(v)").font(.system(size: 11)).monospacedDigit().foregroundStyle(.secondary).frame(width: 28, alignment: .trailing)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack { SectionHeader(title: "Highest fit scores", subtitle: "Full evaluations · eligibility remains separate"); Spacer(); Button("All opportunities") { filter = JobFilter(); page = .jobs }.buttonStyle(.link) }
                        let top = data.jobs.filter { !$0.archived && $0.score != nil && $0.report != nil }.sorted { ($0.score ?? 0) > ($1.score ?? 0) }.prefix(4)
                        if top.isEmpty {
                            Text("No evaluated matches are cleared for recommendation yet. Review geographic and academic eligibility in Jobs.")
                                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.vertical, 6)
                        }
                        ForEach(Array(top)) { j in
                            Button { selection = j.id; filter = JobFilter(status: "All"); page = .jobs } label: {
                                HStack(spacing: 10) {
                                    LogoView(company: j.company, size: 26)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(j.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                        Text("\(j.company) · \(j.category ?? "Unspecified") · \(j.salaryText)").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing) { Text(Fmt.short(j.posted)).font(.system(size: 10)).foregroundStyle(.secondary); if let deadline = j.deadline { Text("Due \(deadline)").font(.system(size: 10)).foregroundStyle(.orange) } }
                                    RemoteBadge(remote: j.remote)
                                    ScoreView(score: j.score).frame(width: 110, alignment: .trailing)
                                    StatusPill(status: j.displayStatus).frame(width: 100, alignment: .trailing)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if j.id != top.last?.id { Divider() }
                        }
                    }
                }
                ApplicationAnalytics(data: data)
            }
            .padding(22)
        }
        .background(Theme.background)
        .onReceive(NotificationCenter.default.publisher(for:SnapshotCapture.scrollNotification)){n in proxy.scrollTo(n.object as? String ?? "dashboard-charts",anchor:.top)}
        }
    }

    private func metric(_ label: String, _ value: Int, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { Text(value.formatted()).fontWeight(.semibold).monospacedDigit(); Text(label).foregroundStyle(.secondary) }
                .font(.system(size: 11)).fixedSize()
        }.buttonStyle(.plain)
    }
    private var header:some View {
        ViewThatFits(in:.horizontal) {
            HStack(alignment:.firstTextBaseline){overviewTitle;Spacer();overviewActions}.frame(minWidth:850)
            VStack(alignment:.leading,spacing:12){overviewTitle;HStack{overviewActions;Spacer()}}
        }
    }
    private var overviewTitle:some View {VStack(alignment:.leading,spacing:4){Text("Your career, in focus.").font(.system(size:34,weight:.semibold)).tracking(-1.1);Text(Brand.tagline+"  ·  State eligibility reviewed separately").font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}}
    private var overviewActions:some View {HStack{Button("Charts",systemImage:"chart.xyaxis.line"){NotificationCenter.default.post(name:SnapshotCapture.scrollNotification,object:nil)};Button("Import…",systemImage:"square.and.arrow.down"){NotificationCenter.default.post(name:Notification.Name("ApplySpaceImport"),object:nil)}
                        EvaluateAllButton()}}
    private func showPopulation(_ id:String) {filter=JobFilter(status:"All",showArchived:true);filter.population=id;page = id.hasPrefix("internships") ? .internships:.jobs}
    private func go(_ status: String) { filter = JobFilter(status: status); page = .jobs }
}

struct SearchButton: View {
    @EnvironmentObject var store: Store
    var internshipsOnly = false
    var body: some View {
        Button { Task { _ = await store.action([internshipsOnly ? "search-internships" : "search"]) } } label: {
            Label(internshipsOnly ? "Search Internships" : "Run Search", systemImage: internshipsOnly ? "graduationcap" : "arrow.triangle.2.circlepath")
        }.buttonStyle(.borderedProminent).disabled(!store.control.canRun)
    }
}

// MARK: - Jobs table

struct JobsView: View {
    @EnvironmentObject var store: Store
    var data: AppData
    @Binding var filter: JobFilter
    @Binding var selection: Job.ID?
    var trackedOnly: Bool
    var internshipsOnly = false
    @State private var sort = [KeyPathComparator(\Job.sortPriority, order: .reverse),KeyPathComparator(\Job.sortScore,order:.reverse)]
    @State private var priorityLevel="All"
    @State private var focus="All tasks"
    @State private var viewMode="Cards"
    @State private var prioritySort="Priority"
    @State private var inspector = false
    @State private var showFilters = false
    @AppStorage("workplaceFilters",store:Theme.shared) private var workplaceFilters=""
    @AppStorage("matchMetric",store:Theme.shared) private var matchMetric="Overall"
    @AppStorage("matchMinimum",store:Theme.shared) private var matchMinimum=0.0
    @AppStorage("matchCompleteness",store:Theme.shared) private var matchCompleteness="All"
    @AppStorage("matchEligibility",store:Theme.shared) private var matchEligibility="All"


    private var statuses: [String] { ["Active", "All", "Discovered", "Evaluated", "EvaluatedAny", "Actionable", "Qualified", "Prepared", "Awaiting Review", "Submitted", "Approved", "Applied", "Responded", "Assessment", "Interview", "Offer", "Rejected", "Discarded", "SKIP", "Needs JD", "Screened out", "Expired"] }

    private var filteredJobs: [Job] {
        var r = data.jobs.filter { j in
            if !matchesWorkplace(j,workplaceFilters) || !matchesCandidate(j,metric:matchMetric,minimum:matchMinimum,completeness:matchCompleteness,eligibility:matchEligibility){return false}
            if let population=filter.population,!data.contains(population,j){return false}
            if internshipsOnly && !["Internship", "Graduate program"].contains(j.category ?? "") { return false }
            if filter.category != "All Opportunities" {
                let expected = ["Internships Only": "Internship", "Full-Time Only": "Full-time", "Part-Time Only": "Part-time", "Graduate Programs": "Graduate program", "Contract Opportunities": "Contract"][filter.category]
                if let expected, j.category != expected { return false }
                if filter.category == "Entry-Level Only" && !j.title.localizedCaseInsensitiveContains("junior") && !j.title.localizedCaseInsensitiveContains("entry") && !j.title.localizedCaseInsensitiveContains("associate") { return false }
            }
            if !filter.employer.isEmpty && !j.company.localizedCaseInsensitiveContains(filter.employer) { return false }
            if filter.deadlineOnly && j.deadline == nil { return false }
            if filter.eligibility != "All" && j.eligibility?.verdict != filter.eligibility { return false }
            if !filter.start.isEmpty && !(j.start ?? "").localizedCaseInsensitiveContains(filter.start) { return false }
            if !filter.postedAfter.isEmpty && String((j.posted ?? "").prefix(10)) < filter.postedAfter { return false }
            if filter.seniority != "All" && !j.title.localizedCaseInsensitiveContains(filter.seniority) { return false }
            if filter.minPay > 0 && (j.salaryMin ?? 0) < filter.minPay { return false }
            if filter.followupsOnly && j.followupDue != true { return false }
            if trackedOnly && !j.isTracked { return false }
            if !filter.showArchived && j.archived { return false }
            switch filter.status {
            case "All": break
            case "EvaluatedAny": if j.score == nil { return false }
            case "Actionable": if !j.actionable { return false }
            case "Offer": if !["Offer", "Hired"].contains(j.status) { return false }
            case "Submitted": if !["Applied", "Responded", "Assessment", "Interview", "Offer", "Hired", "Rejected"].contains(j.status) { return false }
            case "Awaiting Review": if j.displayStatus != "Awaiting Review" { return false }
            case "Prepared": if j.documentsApproved != true || !j.documentsReady || ["Applied", "Responded", "Assessment", "Interview", "Offer", "Hired", "Rejected"].contains(j.status) { return false }
            case "Active": if j.workflow?.active != true { return false }
            default: if j.displayStatus != filter.status && j.status != filter.status { return false }
            }
            if filter.industry != "All" && (j.industry ?? "Other / unlabeled") != filter.industry { return false }
            if filter.remote != "All" && j.remote.verdict != filter.remote && j.remoteEligibility?.state != filter.remote { return false }
            if filter.minScore > 0 && (j.score ?? 0) < filter.minScore { return false }
            if filter.freshOnly && j.fresh != true { return false }
            if !filter.text.isEmpty {
                let t = filter.text.lowercased()
                if !(j.company.lowercased().contains(t) || j.title.lowercased().contains(t) || (j.location ?? "").lowercased().contains(t)) { return false }
            }
            return true
        }
        r.sort(using: sort)
        return r
    }

    var rows:[Job] {filteredJobs.filter{matchesPriority($0.actionPriority,level:priorityLevel,focus:focus)}}

    var body: some View {
        let list = rows
        VStack(spacing: 0) {
            VStack(alignment:.leading,spacing:17){
                VStack(alignment:.leading,spacing:12) {
                    HStack(alignment:.firstTextBaseline) {VStack(alignment:.leading,spacing:6){Text(internshipsOnly ? "Internships":"All Opportunities").font(.system(size:30,weight:.semibold)).tracking(-0.8)};Spacer();Text("\(list.count) shown · \(data.count(internshipsOnly ? "internships":"active")) active · \(data.count(internshipsOnly ? "internships-all":"all")) saved").font(.system(size:12)).foregroundStyle(.secondary).monospacedDigit()}
                    if internshipsOnly {Text("\(data.count("internship-type")) saved internships · \(data.count("graduate-type")) graduate programs · Graduation and enrollment requirements remain subject to the reviewed profile and employer evidence.").font(.system(size:11)).foregroundStyle(.secondary).lineLimit(2)}
                    WrappingControls(spacing:10) {
                        Picker("View",selection:$viewMode){Text("Cards").tag("Cards");Text("Table").tag("Table")}.labelsHidden().pickerStyle(.segmented).frame(width:145)
                        Picker("Sort",selection:$prioritySort){ForEach(["Priority","Qualification","Employer","Deadline","Evidence match","Technical match","Education match","Experience match","Geographic eligibility","Evidence completeness"],id:\.self){Text($0)}}.frame(width:175)
                        EvaluateAllButton()
                        if internshipsOnly {SearchButton(internshipsOnly:true)}
                        Button {inspector.toggle()}label:{Label("Details",systemImage:"sidebar.right")}.help("Show selected opportunity details")
                    }
                }
                PriorityControls(priorities:filteredJobs.compactMap{$0.actionPriority},level:$priorityLevel,focus:$focus)
            }.padding(24)
            if let id=filter.population,let population=data.population(id){HStack{Text(population.label+" · "+population.definition).font(.system(size:11)).foregroundStyle(Theme.muted);Spacer();Button("Clear scope"){filter=JobFilter()}}.padding(.horizontal,24).padding(.bottom,10)}
            WrappingControls{WorkplaceFilter(selections:$workplaceFilters)
            MatchFilterControls(metric:$matchMetric,minimum:$matchMinimum,completeness:$matchCompleteness,eligibility:$matchEligibility)}.padding(.horizontal,24).padding(.bottom,12)
            filterBar(count: list.count)
            Divider()
            Group {
            if viewMode=="Cards" {
                ScrollView {LazyVGrid(columns:[GridItem(.adaptive(minimum:350),spacing:16)],alignment:.leading,spacing:16){ForEach(list){j in OpportunityQueueCard(job:j,entry:data.center?.entries.first{$0.jobId==j.id},selected:selection==j.id){selection=j.id}.contextMenu{Button("Open posting"){store.open(j.url)};Button(j.archived ? "Restore":"Archive"){Task{_ = await store.action([j.archived ? "unarchive":"archive",j.id])}}}}}.padding(24)}.overlay{if list.isEmpty{ContentUnavailableView("No matching opportunities",systemImage:"line.3.horizontal.decrease.circle",description:Text("Adjust filters; all records are preserved."))}}
            } else {
            Table(list, selection: $selection, sortOrder: $sort) {
                TableColumn("Priority",value:\.sortPriority){j in PriorityBadge(priority:j.actionPriority,compact:true)}.width(min:85,ideal:98)
                TableColumn("Company", value: \.company) { j in
                    HStack(spacing: 8) { RoundedRectangle(cornerRadius:2).fill(j.actionPriority?.tint ?? Theme.blue).frame(width:3,height:28);LogoView(company: j.company); Text(j.company).font(.system(size: 12, weight: .medium)).lineLimit(1) }
                }
                .width(min: 130, ideal: 170)
                TableColumn("Position", value: \.title) { j in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            if j.fresh == true { Text("NEW").font(.system(size: 9, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 4).padding(.vertical, 1).background(Capsule().fill(Color.green)) }
                            if j.evaluating == true { ProgressView().controlSize(.mini) }
                            Text(j.title).font(.system(size: 12)).lineLimit(1)
                        }
                        if let l = j.location, !l.isEmpty { Text(l).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
                        Text(j.actionPriority?.nextAction ?? "Review opportunity").font(.system(size:9,weight:.medium)).foregroundStyle(j.actionPriority?.tint ?? Theme.blue).lineLimit(1)
                    }
                }
                .width(min: 200, ideal: 280)
                if !inspector {
                TableColumn("Industry", value: \.sortIndustry) { j in Text(j.industry ?? "—").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                    .width(min: 80, ideal: 120)
                TableColumn("Salary", value: \.sortSalary) { j in Text(j.salaryText).font(.system(size: 11)).monospacedDigit().foregroundStyle(j.salaryMin == nil ? .tertiary : .primary) }
                    .width(min: 90, ideal: 115)
                }
                TableColumn("Workplace", value: \.sortRemote) { j in WorkplaceBadge(job:j) }
                    .width(min: 110, ideal: 125)
                TableColumn("Match", value: \.sortMatch) { j in CandidateMatchButton(job:j) }
                    .width(min: 90, ideal: 110)
                if !inspector {
                TableColumn("Posted", value: \.sortPosted) { j in Text(Fmt.short(j.posted)).font(.system(size: 11)).foregroundStyle(.secondary) }
                    .width(min: 80, ideal: 95)
                }
                TableColumn("Status", value: \.displayStatus) { j in StatusPill(status: j.displayStatus) }
                    .width(min: 110, ideal: 125)
            }
            .contextMenu(forSelectionType: Job.ID.self) { ids in
                if let id = ids.first, let j = data.jobs.first(where: { $0.id == id }) {
                    Button("Open posting") { store.open(j.url) }
                    Button(j.approved ? "Remove approval" : "Approve to apply") { Task { _ = await store.action([j.approved ? "unapprove" : "approve", j.id]) } }
                    Button(j.archived ? "Restore" : "Archive") { Task { _ = await store.action([j.archived ? "unarchive" : "archive", j.id]) } }
                }
            } primaryAction: { ids in
                if let id = ids.first, let j = data.jobs.first(where: { $0.id == id }) { store.open(j.url) }
            }
            .overlay {
                if list.isEmpty { ContentUnavailableView("No jobs match these filters", systemImage: "line.3.horizontal.decrease.circle", description: Text("Clear a filter or run a search.")) }
            }
            }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:SnapshotCapture.configurationNotification)){n in if SnapshotCapture.active,let c=n.object as? [String:String] {workplaceFilters=c["workplaceFilter"] ?? "";priorityLevel=c["priority"] ?? "All";viewMode=c["mode"] ?? "Cards";showFilters=c["filters"]=="open"}}
        .onChange(of:prioritySort){switch prioritySort{case "Geographic eligibility":sort=[KeyPathComparator(\Job.sortGeography)];case "Evidence completeness":sort=[KeyPathComparator(\Job.sortEvidenceCoverage,order:.reverse)];case "Evidence match":sort=[KeyPathComparator(\Job.sortMatch,order:.reverse)];case "Technical match":sort=[KeyPathComparator(\Job.sortTechnical,order:.reverse)];case "Education match":sort=[KeyPathComparator(\Job.sortEducation,order:.reverse)];case "Experience match":sort=[KeyPathComparator(\Job.sortExperience,order:.reverse)];case "Qualification":sort=[KeyPathComparator(\Job.sortScore,order:.reverse)];case "Employer":sort=[KeyPathComparator(\Job.company)];case "Deadline":sort=[KeyPathComparator(\Job.sortDeadline)];default:sort=[KeyPathComparator(\Job.sortPriority,order:.reverse),KeyPathComparator(\Job.sortScore,order:.reverse)]}}
        .onChange(of: selection) { if selection != nil { inspector = true } }
        .navigationTitle(trackedOnly ? "Applications" : internshipsOnly ? "Internships" : "All Opportunities")
        .inspector(isPresented: $inspector) {
            Group {
                if let id = selection, let j = rows.first(where: { $0.id == id }) { JobDetail(job: j) }
                else { ContentUnavailableView("Select a job", systemImage: "sidebar.right", description: Text("Details, AI explanation and actions appear here.")) }
            }
            .inspectorColumnWidth(min: 320, ideal: 380, max: 520)
        }

    }

    private func filterBar(count:Int)->some View {
        HStack(spacing:12) {
            HStack(spacing:7){Image(systemName:"magnifyingglass").foregroundStyle(.secondary);TextField("Title or location",text:$filter.text).textFieldStyle(.plain)}.padding(9).background(Theme.card,in:RoundedRectangle(cornerRadius:8))
            Button {showFilters.toggle()}label:{Label("Filters",systemImage:filter == JobFilter() ? "line.3.horizontal.decrease":"line.3.horizontal.decrease.circle.fill")}.help("Status, industry, remote, eligibility, pay, dates and all opportunity filters")
                .popover(isPresented:$showFilters,arrowEdge:.bottom){filterOptions}
            if filter != JobFilter(){Button("Reset"){filter=JobFilter()}.buttonStyle(.link)}
        }.controlSize(.small).padding(.horizontal,24).padding(.bottom,14)
    }
    private var filterOptions:some View {
        Form {
            Section("Opportunity filters") {
                Picker("Status",selection:$filter.status){ForEach(statuses,id:\.self){Text($0 == "EvaluatedAny" ? "Evaluated (all statuses)":$0)}}
                Picker("Industry",selection:$filter.industry){Text("All").tag("All");ForEach(data.charts.industryCounts.keys.sorted(),id:\.self){Text($0).tag($0)}}
                Picker("Remote",selection:$filter.remote){Text("All").tag("All");Text("State confirmed").tag("eligible");Text("Remote unverified").tag("unverified");Text("Ineligible").tag("ineligible");Text("Insufficient information").tag("unknown")}
                Picker("Match",selection:$filter.minScore){Text("Any").tag(0.0);Text("≥ 3.5").tag(3.5);Text("≥ 4.0").tag(4.0);Text("≥ 4.5").tag(4.5)}
                Picker("Category",selection:$filter.category){ForEach(["All Opportunities","Internships Only","Full-Time Only","Part-Time Only","Entry-Level Only","Graduate Programs","Contract Opportunities"],id:\.self){Text($0)}}
                TextField("Employer",text:$filter.employer)
                Picker("Enrollment",selection:$filter.eligibility){ForEach(["All","Potentially eligible","Eligibility unverified","Return-to-school review","Graduation conflict"],id:\.self){Text($0)}}
                TextField("Start / season",text:$filter.start)
                TextField("Posted after YYYY-MM-DD",text:$filter.postedAfter)
                Picker("Level",selection:$filter.seniority){ForEach(["All","Intern","Junior","Associate","Graduate","Senior"],id:\.self){Text($0)}}
                Picker("Annual pay",selection:$filter.minPay){Text("Any / undisclosed").tag(0.0);Text("$40k+").tag(40000.0);Text("$50k+").tag(50000.0);Text("$75k+").tag(75000.0)}
                Toggle("Has deadline",isOn:$filter.deadlineOnly)
                Toggle("New (72 h)",isOn:$filter.freshOnly)
                Toggle("Archived",isOn:$filter.showArchived)
                Toggle("Follow-ups due",isOn:$filter.followupsOnly)
            }
            HStack{Button("Reset filters"){filter=JobFilter()};Spacer();Button("Done"){showFilters=false}.keyboardShortcut(.defaultAction)}
        }.formStyle(.grouped).frame(width:460,height:500)
    }

}

// MARK: - Job detail / actions

struct JobDetail: View {
    @EnvironmentObject var store: Store
    var job: Job
    @State private var confirmEvaluate = false
    @State private var confirmDismiss = false
    @State private var confirmPrepare = false
    @State private var reviewDocumentID: String?
    @State private var previewURL: URL?
    @State private var statusToRecord = ""
    @State private var confirmStatus = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 12) {
                    LogoView(company: job.company, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(job.title).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        Text(job.company).font(.system(size: 13)).foregroundStyle(.secondary)
                        WrappingControls{StatusPill(status:job.displayStatus);WorkplaceBadge(job:job);CandidateMatchButton(job:job)}.padding(.top, 3)
                    }
                }
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 7) {
                    row("Saved evaluation", AnyView(HStack(spacing: 8) { ScoreView(score: job.score, compact: false); if let s = job.score100 { Text("· \(s)/100 suitability").font(.system(size: 11)).foregroundStyle(.secondary) } }))
                    row("Salary", AnyView(Text(job.salaryText)))
                    row("Location", AnyView(Text(job.location?.isEmpty == false ? job.location! : "—")))
                    row("Remote", AnyView(Text(job.remote.text).foregroundStyle(Palette.remote(job.remote.verdict)).fixedSize(horizontal: false, vertical: true)))
                    row("Category", AnyView(Text(job.category ?? "Unspecified")))
                    row("Deadline", AnyView(Text(job.deadline ?? "Not advertised")))
                    row("Start", AnyView(Text(job.start ?? "Not advertised")))
                    if let checked = job.checkedAt { row("Verified", AnyView(Text("\(job.liveness ?? "uncertain") · \(Fmt.short(checked))"))) }
                    row("Posted", AnyView(Text(Fmt.short(job.posted))))
                    row("Found", AnyView(Text(Fmt.short(job.discovered))))
                    row("Industry", AnyView(Text(job.industry ?? "—")))
                    if let n = job.trackerNum { row("Tracker", AnyView(Text("#\(n)\(job.reportNum.map { " · report \($0)" } ?? "")"))) }
                }
                .font(.system(size: 12))

                if let e = job.eligibility {
                    Card { VStack(alignment: .leading, spacing: 8) {
                        Label(e.verdict, systemImage: "graduationcap").font(.system(size: 12, weight: .semibold))
                        Text("Compare with your reviewed graduation date. Enrollment at the internship start remains subject to employer confirmation.").font(.system(size: 11)).foregroundStyle(.secondary)
                        ForEach(e.evidence.prefix(6), id: \.self) { Text($0).font(.system(size: 11)).textSelection(.enabled) }
                    } }
                }
                actions

                if let w = store.work[job.id] { workBanner(w) }
                if job.expired == true {
                    Label("This posting appears to be closed (checked against the employer's job board). It is not evaluated or prepared.", systemImage: "calendar.badge.exclamationmark")
                        .font(.system(size: 11)).foregroundStyle(.red).padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.08)))
                }
                if let r = job.screenReason, job.status == "Discovered" {
                    Label("Screened out automatically (no AI used): \(r). Review the source and requirements before evaluation.", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 11)).foregroundStyle(.secondary).padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                }

                if let r = job.report {
                    Card(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack { Label("AI evaluation", systemImage: "sparkles").font(.system(size: 12, weight: .semibold)); Spacer(); if let d = r.decision { Pill(text: d, color: .indigo) } }
                            if let v = r.verdict { Text(v).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true) }
                            if !r.strengths.isEmpty {
                                Text("Why you qualify").font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
                                ForEach(r.strengths, id: \.self) { bullet($0, "checkmark.circle.fill", .green) }
                            }
                            if !r.gaps.isEmpty {
                                Text("Potential weaknesses").font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                                ForEach(r.gaps, id: \.self) { bullet($0, "exclamationmark.triangle.fill", .orange) }
                            }
                            if let n = r.nextAction { Text("Next: \(n)").font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                            Button("Open full report") { store.openFile(r.path) }.buttonStyle(.link).font(.system(size: 11))
                        }
                    }
                } else {
                    Card(padding: 14) {
                        Label("Not evaluated yet. Evaluate to get a 1–5 match score, the 100-point suitability score, and an explanation of strengths and gaps.", systemImage: "sparkles")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }

                ApplicationMaterialsView(job: job)
                if let notes = job.notes, !notes.isEmpty {
                    Text(notes).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
        }
        .sheet(isPresented: Binding(get: { reviewDocumentID != nil }, set: { if !$0 { reviewDocumentID = nil } })) {
            if let id = reviewDocumentID { MasterDocumentReview(documentID: id).environmentObject(store) }
        }
        .sheet(isPresented: Binding(get: { previewURL != nil }, set: { if !$0 { previewURL = nil } })) {
            if let url = previewURL { VStack { HStack { Text(url.lastPathComponent).font(.headline); Spacer(); Button("Done") { previewURL = nil } }.padding(); DocumentPreview(url: url) }.frame(minWidth: 700, minHeight: 700) }
        }
        .confirmationDialog("Evaluate this job with the selected provider?", isPresented: $confirmEvaluate) {
            Button("Evaluate") { Task { await store.runWorker(job: job, kind: "evaluate", input: job.url ?? "") } }
        } message: {
            Text("Runs the ApplySpace evaluation through the selected provider. Subscription usage is checked first; local Ollama uses installed weights. Writes a report and a tracker row; nothing is submitted.")
        }
        .confirmationDialog("Prepare résumé and cover letter drafts?", isPresented: $confirmPrepare) {
            Button("Prepare PDF + DOCX drafts") { Task { await store.runWorker(job: job, kind: "pdf", input: job.reportNum ?? "") } }
        } message: {
            Text("Creates drafts directly from copies of your original Word masters. Conservative tailoring is the default. Review the originals and changes before approving; bulk generation is paused.")
        }
        .confirmationDialog("Record \(statusToRecord == "Applied" ? "Submitted" : statusToRecord)?", isPresented: $confirmStatus) {
            Button("Confirm this already happened") { Task { _ = await store.action(["status", job.id, statusToRecord, job.status]) } }
        } message: { Text("Updates your application tracker only. Confirm Submitted only after you have reviewed and submitted the application yourself.") }
        .confirmationDialog("Dismiss this job?", isPresented: $confirmDismiss) {
            Button("Dismiss", role: .destructive) { Task { _ = await store.action(["dismiss", job.id]) } }
        } message: {
            Text(job.source == "pipeline" ? "Marks it skipped in your pipeline inbox (reversible)." : "Sets tracker status to Discarded.")
        }
    }

    private var actions: some View {
        let running: Bool = { if case .running = store.work[job.id] { return true }; return false }()
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button { store.open(job.url) } label: { Label("Open", systemImage: "safari") }
                Button { confirmEvaluate = true } label: { Label(job.score == nil ? "Evaluate" : "Evaluated", systemImage: "sparkles") }
                    .disabled(job.url == nil || running || job.score != nil)
                Button { confirmPrepare = true } label: { Label("Prepare", systemImage: "doc.badge.plus") }
                    .disabled(job.reportNum == nil || running)
                    .help(job.reportNum == nil ? "Evaluate first" : "Tailored résumé and cover letter")
            }
            HStack(spacing: 8) {
                Button { Task { _ = await store.action([job.approved ? "unapprove" : "approve", job.id]) } } label: {
                    Label(job.approved ? "Approved" : "Approve", systemImage: job.approved ? "checkmark.seal.fill" : "checkmark.seal")
                }
                .tint(.teal)
                .help("Marks the job as approved for you to apply. Nothing is submitted.")
                Button(role: .destructive) { confirmDismiss = true } label: { Label("Dismiss", systemImage: "hand.thumbsdown") }
                    .disabled(!(job.source == "pipeline" || ["Evaluated", "SKIP"].contains(job.status)))
                Button { Task { _ = await store.action([job.archived ? "unarchive" : "archive", job.id]) } } label: {
                    Label(job.archived ? "Restore" : "Archive", systemImage: job.archived ? "tray.and.arrow.up" : "archivebox")
                }
            }
            if job.isTracked {
                Menu("Record application outcome…") {
                    ForEach(["Applied", "Responded", "Assessment", "Interview", "Offer", "Hired", "Rejected", "Discarded"], id: \.self) { status in
                        Button(status == "Applied" ? "I submitted this application" : status) { statusToRecord = status; confirmStatus = true }
                    }
                }
            }
        }
        .controlSize(.regular)
        .buttonStyle(.bordered)
    }

    private func workBanner(_ w: WorkState) -> some View {
        let (text, color, icon): (String, Color, String) = {
            switch w {
            case .running(let t): return (t, .blue, "hourglass")
            case .done(let t): return (t, .green, "checkmark.circle.fill")
            case .failed(let t): return (t, .orange, "exclamationmark.triangle.fill")
            }
        }()
        return HStack(alignment: .top, spacing: 8) {
            if case .running = w { ProgressView().controlSize(.small) } else { Image(systemName: icon).foregroundStyle(color) }
            Text(text).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if case .running = w {} else { Button { store.work[job.id] = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain).foregroundStyle(.secondary) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.10)))
    }

    private func row(_ k: String, _ v: AnyView) -> some View {
        GridRow { Text(k).foregroundStyle(.secondary).gridColumnAlignment(.trailing); v }
    }
    private func bullet(_ t: String, _ icon: String, _ c: Color) -> some View {
        HStack(alignment: .top, spacing: 6) { Image(systemName: icon).font(.system(size: 10)).foregroundStyle(c).padding(.top, 2); Text(t).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true) }
    }
}

// MARK: - Activity

struct ActivityView: View {
    var data: AppData
    @State private var kind = "all"
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Activity").font(.system(size: 20, weight: .bold))
                Spacer()
                Picker("", selection: $kind) {
                    Text("All").tag("all"); Text("Searches").tag("search"); Text("Applications").tag("tracker"); Text("Your actions").tag("action"); Text("Email").tag("email")
                }.pickerStyle(.segmented).frame(width: 420)
            }
            .padding(18)
            List(data.activity.filter { kind == "all" || $0.kind == kind }) { a in
                HStack(spacing: 12) {
                    Image(systemName: icon(a.kind)).foregroundStyle(color(a.kind)).frame(width: 26, height: 26).background(Circle().fill(color(a.kind).opacity(0.12)))
                    Text(a.text).font(.system(size: 12))
                    Spacer()
                    Text(Fmt.relative(a.at)).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 3)
            }
        }
        .navigationTitle("Activity")
    }
    private func icon(_ k: String) -> String { ["search": "magnifyingglass", "tracker": "tablecells", "action": "hand.tap", "email": "envelope"][k] ?? "circle" }
    private func color(_ k: String) -> Color { ["search": .blue, "tracker": .indigo, "action": .teal, "email": .purple][k] ?? .gray }
}

// MARK: - Email

struct LegacyEmailView: View {
    @EnvironmentObject var store: Store
    var data: AppData
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Email").font(.system(size: 20, weight: .bold))
                Card {
                    HStack(spacing: 12) {
                        Image(systemName: data.mail.enabled ? "envelope.badge.shield.half.filled" : "envelope.open").font(.system(size: 22)).foregroundStyle(data.mail.enabled ? .green : .secondary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(data.mail.enabled ? "Watching your inbox (read-only)" : "Email monitoring is off").font(.system(size: 13, weight: .semibold))
                            Text(data.mail.enabled ? "Checked every 30 minutes. Never sends, deletes or changes email. Tracker changes wait for your approval below."
                                 : "When you authorize it, ApplySpace reads recent mail read-only, detects confirmations, interviews, rejections and offers, and suggests tracker updates for you to approve. The password is kept in your macOS Keychain.")
                                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        if !data.mail.enabled {
                            Button("Set up…") { NSWorkspace.shared.open(URL(fileURLWithPath: (NSHomeDirectory() as NSString).appendingPathComponent("Applications/ApplySpace Email Setup.app"))) }
                        }
                    }
                }
                SectionHeader(title: "Suggested tracker updates", subtitle: data.mail.pending.isEmpty ? "Nothing waiting." : nil)
                ForEach(data.mail.pending) { p in
                    Card(padding: 12) {
                        HStack {
                            LogoView(company: p.company, size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) { Text(p.company).font(.system(size: 12, weight: .semibold)); StatusPill(status: p.from_status); Image(systemName: "arrow.right").font(.system(size: 9)); StatusPill(status: p.to_status) }
                                Text(p.subject ?? "").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Button("Approve") { Task { await store.approveMail(p.id, approve: true) } }.buttonStyle(.borderedProminent)
                            Button("Dismiss") { Task { await store.approveMail(p.id, approve: false) } }
                        }
                    }
                }
            }
            .padding(22)
        }
        .navigationTitle("Email")
    }
}

// MARK: - Automation control panel

struct EvaluateAllButton: View {
    @EnvironmentObject var store: Store
    @State private var confirm = false
    var body: some View {
        let ev = store.data?.automation?.evaluation
        Button { confirm = true } label: {
            Label(ev?.running == true ? "Evaluating \(ev!.done)/\(ev!.total)…" : "Evaluate All", systemImage: "sparkles")
        }
        .disabled(!store.control.canRun)
        .confirmationDialog("Evaluate all outstanding jobs?", isPresented: $confirm) {
            Button("Start evaluation queue") { Task { _ = await store.action(["evaluate-all"]) } }
        } message: {
            Text("First a free screen drops off-target, too-senior, non-remote, duplicate and expired postings. The rest are evaluated with your selected provider, newest and most junior first, up to \(ev?.budgetLimit ?? 25) per day, pausing if verified subscription usage reaches 80%. Strong matches (4.0+) get a tailored résumé and cover-letter draft. Nothing is ever submitted.")
        }
    }
}

struct AutomationView: View {
    @EnvironmentObject var store: Store
    var data: AppData
    private let cols = Array(repeating: GridItem(.flexible(minimum: 220), spacing: 14, alignment: .top), count: 2)

    var body: some View {
        ScrollView {
            if let a = data.automation {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Automation").font(.system(size: 24, weight: .bold))
                            Text("On-demand workflows preserve progress. Scheduling is optional; your Mac can sleep.").font(.system(size: 12)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        EvaluateAllButton()
                        SearchButton()
                    }
                    Card {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Operating mode").font(.system(size: 13, weight: .semibold))
                                Picker("", selection: Binding(get: { a.mode ?? "on-demand" }, set: { mode in Task { _ = await store.action(["mode", mode]) } })) {
                                    Text("On Demand").tag("on-demand"); Text("On Launch").tag("on-launch"); Text("Scheduled").tag("scheduled")
                                }.pickerStyle(.segmented).frame(maxWidth: 420)
                                Spacer()
                                Button("Stop Search",role:.destructive) { Task { await store.searchAction("stop") } }.disabled(!store.control.canStop)
                            }
                            Text("\(store.control.status) · \(store.control.step ?? "Ready")").font(.system(size:12)).foregroundStyle(.secondary)
                            Text("Maximum 25 evaluations per day. Select an available provider below; unfinished stages are retained. No API-key services or automatic credit fallback.").font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                    }
                    Card {VStack(alignment:.leading,spacing:12){SectionHeader(title:"Search progress",subtitle:"Detailed controls and saved execution checkpoints");SearchControlStrip(status:store.control,busy:store.controlBusy,action:{command in Task{await store.searchAction(command)}},refresh:{Task{await store.regenerate()}});SearchProgressDetails(store:store)}}
                    DocumentCustomizationSettings(data: data)
                    ProviderSettings(data: data)
                    LazyVGrid(columns: cols, spacing: 14) {
                        searchCard(a)
                        evalCard(a)
                    }
                    LazyVGrid(columns: cols, spacing: 14) {
                        sourcesCard(a)
                        servicesCard(a)
                    }
                    errorsCard(a)
                    screenedCard
                }
                .padding(22)
            } else {
                ContentUnavailableView("Automation status unavailable", systemImage: "gearshape.2").padding(40)
            }
        }
        .navigationTitle("Automation")
    }

    private func stat(_ k: String, _ v: String, _ c: Color = .primary) -> some View {
        HStack { Text(k).font(.system(size: 11)).foregroundStyle(.secondary); Spacer(); Text(v).font(.system(size: 12, weight: .medium)).foregroundStyle(c).monospacedDigit() }
    }

    private func searchCard(_ a: Automation) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label("Job search", systemImage: "magnifyingglass").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Pill(text: a.search.running ? "Running" : a.mode == "scheduled" ? "Scheduled" : "On Demand", color: a.search.running ? .orange : .green)
                }
                stat("Schedule", a.search.schedule)
                stat("Last search", a.search.last.map { "\(Fmt.short($0)), \(Fmt.relative($0))" } ?? "—")
                stat("Next search", a.search.next.map { (Fmt.date($0) ?? Date()).formatted(date: .abbreviated, time: .shortened) } ?? "—")
                stat("Postings read last time", a.search.lastFound.formatted())
                stat("New remote matches last time", "\(a.search.lastNew)")
                Text("Zero cost: public job-board APIs only, no AI.").font(.system(size: 10)).foregroundStyle(Theme.muted)
            }
        }
    }

    private func evalCard(_ a: Automation) -> some View {
        let e = a.evaluation
        let provider = data.providers?.providers.first { $0.id == data.providers?.selected }
        let paused = e.paused || provider?.available != true
        return Card {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label("AI evaluation", systemImage: "sparkles").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Pill(text: e.running ? "Running" : paused ? "Paused" : "Ready", color: e.running ? .orange : paused ? .gray : .green)
                }
                if e.running, let c = e.current {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(c.company): \(c.title)").font(.system(size: 11, weight: .medium)).lineLimit(1)
                            Text(c.step ?? "Evaluating").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                if e.running && e.total > 0 {
                    ProgressView(value: Double(e.done), total: Double(max(e.total, 1))) { Text("\(e.done) of \(e.total) in this run").font(.system(size: 10)) }
                }
                if let provider {
                    Text(provider.name).font(.system(size: 12, weight: .medium))
                    Text(provider.reason).font(.system(size: 11)).foregroundStyle(.secondary)
                    ForEach(provider.rows, id: \.label) { r in
                        VStack(alignment: .leading, spacing: 2) {
                            stat(r.label, "\(Int(r.percent))%", r.percent >= 80 ? .orange : .green)
                            if let reset = r.resets { Text("Resets \(reset)").font(.system(size: 10)).foregroundStyle(.secondary) }
                        }
                    }
                    if let stamp = provider.checkedAt { Text("Checked \(Fmt.relative(stamp))").font(.system(size: 10)).foregroundStyle(.secondary) }
                }
                Button("Check selected provider") { Task { _ = await store.action(["usage"]); await store.regenerate() } }.controlSize(.small)
                stat("Today's budget", "\(e.budgetUsed) / \(e.budgetLimit) evaluations")
                stat("Last run", e.lastRun.map { Fmt.relative($0) } ?? "—")
                stat("Next check", e.next.map { (Fmt.date($0) ?? Date()).formatted(date: .omitted, time: .shortened) } ?? "—")
                if let r = e.pausedReason { Text(r).font(.system(size: 10)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                Text("Selected provider is used. Subscription providers pause at 80% or unknown usage; Ollama stays local.").font(.system(size: 10)).foregroundStyle(Theme.muted)
            }
        }
    }

    private func sourcesCard(_ a: Automation) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 9) {
                Label("Sources", systemImage: "building.2").font(.system(size: 13, weight: .semibold))
                stat("Employer career boards searched", a.sources.employers.formatted())
                stat("Awaiting verification (Workday)", "\(a.sources.pendingEmployers)")
                stat("Remote job boards", "\(a.sources.boards.count)")
                Text(a.sources.boards.joined(separator: " · ")).font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func servicesCard(_ a: Automation) -> some View {
        let names = [("search", "Job search"), ("evaluation", "Evaluation queue"), ("dashboard", "Dashboard server"), ("email", "Email watcher"), ("monitor", "Menu-bar monitor")]
        return Card {
            VStack(alignment: .leading, spacing: 9) {
                Label("Background services", systemImage: "server.rack").font(.system(size: 13, weight: .semibold))
                ForEach(names, id: \.0) { key, label in
                    let ag = a.agents[key]
                    HStack {
                        Circle().fill(ag?.loaded == true ? (ag?.state == "running" ? Color.orange : Color.green) : Color.red).frame(width: 7, height: 7)
                        Text(label).font(.system(size: 11))
                        Spacer()
                        Text(ag?.loaded == true ? (ag?.state == "running" ? "running" : "ready") : "not installed").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func errorsCard(_ a: Automation) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack { Label("Errors and warnings", systemImage: "exclamationmark.triangle").font(.system(size: 13, weight: .semibold)); Spacer(); Text(a.errors.isEmpty ? "None" : "\(a.errors.count)").font(.system(size: 11)).foregroundStyle(.secondary) }
                if a.errors.isEmpty { Text("Everything ran cleanly.").font(.system(size: 11)).foregroundStyle(.secondary) }
                ForEach(a.errors) { e in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill").font(.system(size: 10)).foregroundStyle(.orange).padding(.top, 2)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.source.capitalized).font(.system(size: 11, weight: .medium))
                            Text(e.message).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        if let at = e.at { Text(Fmt.relative(at)).font(.system(size: 10)).foregroundStyle(Theme.muted) }
                    }
                }
            }
        }
    }

    private var screenedCard: some View {
        let s = data.jobs.filter { $0.displayStatus == "Screened out" || $0.displayStatus == "Expired" }
        return Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Filtered without AI", subtitle: "Off-target, too senior, not remote, duplicate or expired. Open Jobs to review the evidence. Confirmed remote and eligibility restrictions are enforced before AI evaluation.")
                if s.isEmpty { Text("Nothing filtered yet.").font(.system(size: 11)).foregroundStyle(.secondary) }
                ForEach(s.prefix(40)) { j in
                    HStack(spacing: 8) {
                        LogoView(company: j.company, size: 20)
                        Text("\(j.company): \(j.title)").font(.system(size: 11)).lineLimit(1)
                        Spacer()
                        Text(j.displayStatus == "Expired" ? "expired" : (j.screenReason ?? "")).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
    }
}

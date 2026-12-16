import SwiftUI
import AppKit

struct OpportunityPulse: View {
    let snapshot: IntelligenceSnapshot
    var open: () -> Void
    var body: some View {Card {VStack(alignment:.leading,spacing:12) {
        HStack {Label("Opportunity Intelligence",systemImage:"scope").font(.system(size:14,weight:.semibold));Spacer();Button("ApplySpace Insights",action:open)}
        HStack(spacing:18) {ForEach(snapshot.counts) {c in VStack(alignment:.leading,spacing:4){Text("\(c.count)").font(.system(size:23,weight:.semibold)).foregroundStyle(Theme.blue);Text(c.label).font(.system(size:11)).foregroundStyle(.secondary)}.frame(maxWidth:.infinity,alignment:.leading)}}
        Text("Actual captured evidence · \(snapshot.jdCoverage) full descriptions · unknown publication dates are not counted as newly posted").font(.system(size:10)).foregroundStyle(.secondary)
    }}}
}
struct IntelligenceView: View {
    @EnvironmentObject var store: Store
    var data: AppData
    @State private var section="recommendations"
    @State private var search=""
    @State private var jobID: String?
    @State private var docID: String?
    @State private var learning=false
    @State private var restoring: String?
    @State private var restoreConfirmed=false
    @State private var priorityLevel="All"
    @State private var priorityFocus="All tasks"
    private var actionable:Bool {["opportunities","quality","coverage","safety","recovery"].contains(section)}
    private func priority(_ i:IntelligenceItem)->ActionPriority {if let id=i.jobId,let p=data.jobs.first(where:{$0.id==id})?.actionPriority{return p};let text=(i.subtitle+" "+i.title).lowercased();let needs=text.contains("failed")||text.contains("unreadable")||text.contains("changed or missing");return taskPriority(needs ? "high":"medium",reason:needs ? "A captured integrity or source error needs review.":"Review the captured evidence; no automated action is taken.",next:"Inspect evidence and choose a safe next action")}

    private var selected: IntelligenceSection? {data.intelligence?.sections.first{$0.id==section}}
    func run(_ args:[String]) {Task {let result = await store.action(args);if result.ok,let path=result.path {store.reveal(path)};await store.regenerate()}}
    func chooseBackup(restore:Bool=false) {let panel=NSOpenPanel();panel.allowedContentTypes=[.gzip];panel.canChooseDirectories=false;panel.canChooseFiles=true;guard panel.runModal() == .OK,let url=panel.url else{return};if restore {restoring=url.path;restoreConfirmed=false}else{run(["recovery-verify",url.path])}}
    func backup() {let panel=NSOpenPanel();panel.title="Choose a private local backup folder";panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true;guard panel.runModal() == .OK,let url=panel.url else{return};run(["recovery-backup",url.path])}
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {VStack(alignment:.leading,spacing:5){Text("ApplySpace Insights").font(.system(size:25,weight:.bold));Text(Brand.tagline).font(.system(size:12)).foregroundStyle(.secondary)};Spacer();Picker("Workspace",selection:$section){Text("Recommendations").tag("recommendations");ForEach(data.intelligence?.sections ?? []){s in Text(s.title).tag(s.id)}}.frame(width:300)}
            if section=="recommendations" {ScrollView{RecommendationWorkspace(data:data)}}
            else if let s=selected {
                Text(s.summary).font(.system(size:12)).foregroundStyle(.secondary)
                if section=="preferences" {HStack {Button("Edit learning and preference weights"){learning=true};Button("Reset learned preferences"){run(["learning-save",centerJSON(["reset":true])])};Text("\(data.intelligence?.learning.decisions ?? 0) distinct candidate decisions").foregroundStyle(.secondary)}.font(.system(size:12))}
                if section=="quality" {HStack{Button("View active résumé master"){store.openFile("documents/ApplySpace-Resume-Master.pdf")};Text("Separate audit stage; original files and approval history remain intact.").font(.caption).foregroundStyle(.secondary)}}
                if section=="coverage" {HStack{Button("Run internship discovery"){run(["search-internships"])};Button("Run expanded pathway discovery"){run(["search-pathways"])};Text("Bounded public-source scans; no access restrictions are bypassed.").font(.caption).foregroundStyle(.secondary)}}
                if section=="recovery" {HStack {Button("Create verified backup…"){backup()};Button("Verify backup…"){chooseBackup()};Button("Restore reviewed snapshot…"){chooseBackup(restore:true)};Menu("Export"){Button("Application history JSON"){run(["history-export","json"])};Button("Application history CSV"){run(["history-export","csv"])};Button("Redacted diagnostics"){run(["diagnostics-export"])}}}}
                if section=="network" {NetworkingWorkspace(data:data)}
                else {
                    if actionable {PriorityControls(priorities:s.items.map{priority($0)},level:$priorityLevel,focus:$priorityFocus)}
                    TextField("Search this workspace",text:$search).textFieldStyle(.roundedBorder)
                    ScrollView {LazyVStack(alignment:.leading,spacing:12) {
                        if s.items.isEmpty {ContentUnavailableView("No captured findings",systemImage:"checklist",description:Text("Missing information stays unknown; no sample statistics are inserted."))}
                        ForEach(s.items.filter{(!actionable||matchesPriority(priority($0),level:priorityLevel,focus:priorityFocus)) && (search.isEmpty||($0.title+" "+$0.subtitle+" "+$0.details.joined(separator:" ")).localizedCaseInsensitiveContains(search))}) {i in
                            Card {VStack(alignment:.leading,spacing:9) {
                                HStack {if actionable{PriorityBadge(priority:priority(i),compact:true)};Text(i.title).font(.system(size:14,weight:.semibold));Spacer();if let score=i.score {Text("\(score)").font(.system(size:21,weight:.semibold)).foregroundStyle(Theme.blue)}}
                                Text(i.subtitle).font(.system(size:12)).foregroundStyle(.secondary).textSelection(.enabled)
                                if !i.tags.isEmpty {Text(i.tags.joined(separator:" · ")).font(.system(size:10)).foregroundStyle(Theme.blue)}
                                if !i.details.isEmpty {DisclosureGroup("Evidence and details") {VStack(alignment:.leading,spacing:6){ForEach(Array(i.details.enumerated()),id:\.offset){_,d in Text(d).font(.system(size:12)).textSelection(.enabled)}}.padding(.top,7)}}
                                HStack {
                                    if let id=i.jobId {Button("Review opportunity"){jobID=id};if section=="quality" {Button("Run quality auditor"){run(["quality-audit",id])};Button("Compare document"){docID=i.id}}else if section=="opportunities" {Menu("My preference"){ForEach(["approved","rejected","deferred","skipped"],id:\.self){choice in Button(choice.capitalized){run(["candidate-decision",id,choice])}}}}}
                                    if let url=i.url {Button("Official/source link"){store.open(url)}}
                                }.controlSize(.small)
                            }}
                        }
                    }.padding(.bottom,15)}
                }
            } else {ContentUnavailableView("Loading intelligence",systemImage:"hourglass")}
        }.padding(22).navigationTitle("ApplySpace Insights")
        .onChange(of:section){search="";priorityLevel="All";priorityFocus="All tasks"}
        .sheet(isPresented:$learning){LearningEditor(data:data).environmentObject(store)}
        .sheet(isPresented:Binding(get:{jobID != nil},set:{if !$0{jobID=nil}})){if let j=data.jobs.first(where:{$0.id==jobID}) {VStack{HStack{Text("ApplySpace Match & Apply").font(.headline);Spacer();Button("Done"){jobID=nil}}.padding();JobDetail(job:j)}.frame(minWidth:850,minHeight:750)}}
        .sheet(isPresented:Binding(get:{docID != nil},set:{if !$0{docID=nil}})){if let id=docID{MasterDocumentReview(documentID:id).environmentObject(store)}}
        .sheet(isPresented:Binding(get:{restoring != nil},set:{if !$0{restoring=nil}})) {VStack(alignment:.leading,spacing:18){Text("Restore a verified private snapshot").font(.title2.bold());Text(restoring ?? "").font(.caption).textSelection(.enabled);Text("The archive is validated before writing. A verified pre-restore backup is created first. Newer files outside the snapshot remain preserved; restored settings and records reflect the selected snapshot.");Button("Verify and inspect snapshot"){if let path=restoring{run(["recovery-verify",path])}};Toggle("I reviewed this snapshot and want to restore its records and settings",isOn:$restoreConfirmed).toggleStyle(.checkbox);HStack{Button("Cancel"){restoring=nil};Button("Restore verified snapshot"){if let path=restoring {run(["recovery-restore",path,"confirmed"]);restoring=nil}}.disabled(!restoreConfirmed)}}.padding(25).frame(width:650)}
    }
}
struct LearningEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let data:AppData
    @State private var enabled=true
    @State private var weights:[String:Int]=[:]
    private var labels:[String] {Array(Set(data.jobs.compactMap{$0.industry}+(data.intelligence?.sections.first(where:{$0.id=="pathways"})?.items.map{$0.title} ?? []))).sorted()}
    var body:some View {VStack(alignment:.leading,spacing:15){HStack{Text("Recommendation preferences").font(.title2.bold());Spacer();Button("Cancel"){dismiss()}};Toggle("Enable personalized recommendations",isOn:$enabled);Text("Adjustments are limited to ±5 priority points. State eligibility and fully remote requirements remain mandatory. Decision patterns require at least five distinct opportunities and never predict hiring outcomes.").font(.system(size:12)).foregroundStyle(.secondary);List(labels,id:\.self){label in Stepper(value:Binding(get:{weights[label] ?? 0},set:{weights[label]=$0}),in:-5...5){HStack{Text(label);Spacer();Text(String(weights[label] ?? 0)).monospacedDigit()}}};Button("Save reviewed preferences"){Task{_ = await store.action(["learning-save",centerJSON(["enabled":enabled,"weights":weights])]);await store.regenerate();dismiss()}}}.padding(25).frame(minWidth:650,minHeight:650).onAppear{enabled=data.intelligence?.learning.enabled ?? true;weights=Dictionary(uniqueKeysWithValues:(data.intelligence?.learning.weights ?? []).map{($0.label,$0.value)})}}
}
struct NetworkingWorkspace: View {
    @EnvironmentObject var store:Store
    let data:AppData
    @State private var contacts:[NetworkContact]=[]
    @State private var selected:String?
    @State private var name=""
@State private var employer=""
@State private var role=""
@State private var email=""
@State private var profile=""
@State private var source=""
@State private var notes=""
@State private var due=""
@State private var draft=""
@State private var referral="Exploring"
    @State private var confirmed=false
    func reload() async {let r=await runNode(["local/tools/app-action.mjs","network-read"]);if let rows=try? JSONDecoder().decode([NetworkContact].self,from:Data(r.out.utf8)){contacts=rows}}
    func load(){guard let c=contacts.first(where:{$0.id==selected})else{return};name=c.name;employer=c.employer;role=c.role ?? "";email=c.email ?? "";profile=c.profile ?? "";source=c.source ?? "";notes=c.notes ?? "";due=c.due ?? "";draft=c.draft ?? "";referral=c.referral ?? "Exploring";confirmed=false}
    var body:some View {HSplitView {
        VStack {Button("New professional contact"){selected=nil;name="";employer="";role="";email="";profile="";source="";notes="";due="";draft="";confirmed=false};List(selection:$selected){ForEach(contacts){c in VStack(alignment:.leading){Text(c.name).bold();Text(c.employer).font(.caption).foregroundStyle(.secondary);if let due=c.due,!due.isEmpty {PriorityBadge(priority:taskPriority(due<centerDateKey(Date()) ? "critical":due==centerDateKey(Date()) ? "high":"medium",reason:"User-saved reminder due \(due). Nothing has been sent.",next:"Review professional contact reminder",facets:["followup"]),compact:true);Text("Reminder: \(due)").font(.caption).foregroundStyle(.secondary)}}.tag(c.id)}}.scrollContentBackground(.hidden).background(Theme.sidebar)}.frame(minWidth:200,maxWidth:280)
        ScrollView {VStack(alignment:.leading,spacing:11){TextField("Professional name",text:$name);TextField("Employer",text:$employer);TextField("Professional role",text:$role);TextField("Professional email (optional)",text:$email);TextField("Public professional profile URL (optional)",text:$profile);TextField("Legitimate source or user-provided context",text:$source);TextField("Local reminder date · YYYY-MM-DD",text:$due);Picker("Referral state",selection:$referral){ForEach(["Exploring","Requested by me","Received","Closed"],id:\.self){Text($0)}};TextField("Private notes",text:$notes,axis:.vertical);Text("Editable outreach draft").font(.headline);TextEditor(text:$draft).frame(minHeight:150).border(Color.secondary.opacity(0.2));Button("Create a professional draft"){draft="Hello \(name),\n\nI am exploring opportunities at \(employer) and would appreciate any perspective you can share on the team's analytical work and recruitment process.\n\nWould you be open to a brief professional conversation?\n\nThank you,"};Toggle("I confirm this is legitimately available or user-provided professional information",isOn:$confirmed).toggleStyle(.checkbox);HStack{Button("Save privately"){var value:[String:Any]=["name":name,"employer":employer,"role":role,"email":email,"profile":profile,"source":source,"notes":notes,"due":due,"draft":draft,"referral":referral,"confirmed":confirmed];if let selected{value["id"]=selected};Task{_ = await store.action(["network-save",centerJSON(value)]);await reload();await store.regenerate()}}.disabled(!confirmed||name.isEmpty||employer.isEmpty);Button("Copy draft"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(draft,forType:.string)}};Text("No email or message is sent. Referral state is recorded only from your explicit input; draft creation does not imply contact occurred.").font(.caption).foregroundStyle(.secondary)}.textFieldStyle(.roundedBorder).padding(.leading,15)}
    }.task{await reload()}.onChange(of:selected){load()}}
}

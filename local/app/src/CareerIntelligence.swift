import SwiftUI
import AppKit

struct AnswerLibraryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    var data: AppData?
    var jobID: String? = nil
    @State private var answers: [PrivateAnswer] = []
    @State private var selected: String?
    @State private var question = ""
    @State private var value = ""
    @State private var scope = "application"
    @State private var application = ""
    @State private var error = ""
    private var current: PrivateAnswer? { answers.first { $0.id == selected } }
    @State private var priorityLevel="All"
    @State private var priorityFocus="All tasks"
    private var answerRows:[PrivateAnswer] {answers.filter{jobID==nil || $0.scope=="profile" || $0.jobId==jobID}}
    private func priority(_ a:PrivateAnswer)->ActionPriority {if let j=(store.data ?? data)?.jobs.first(where:{$0.id==a.jobId}),let p=j.actionPriority{return p};return taskPriority(a.status=="confirmed" ? "low":"medium",reason:a.status=="confirmed" ? "This exact revision is confirmed; sensitive questions still require personal review.":"A draft answer needs your review.",next:a.status=="confirmed" ? "Review when required by an employer":"Review and confirm this answer",facets:a.status=="confirmed" ? []:["screening"])}
    private var visible:[PrivateAnswer] {answerRows.filter{matchesPriority(priority($0),level:priorityLevel,focus:priorityFocus)}.sorted{priority($0).rank>priority($1).rank}}

    func reload() async {
        let r=await runNode(["local/tools/app-action.mjs","answers-read"])
        if r.code == 0, let a=try? JSONDecoder().decode([PrivateAnswer].self,from:Data(r.out.utf8)) { answers=a; error="" }
        else { error="Private answers could not be loaded. Nothing was replaced." }
    }
    func editSelection() { guard let a=current else {return}; question=a.question;value=a.value;scope=a.scope;application=a.jobId ?? jobID ?? "" }
    var body: some View {
        VStack(alignment:.leading,spacing:14) {
            HStack { Text("Answer Library").font(.system(size:25,weight:.bold));Spacer();if jobID != nil {Button("Done"){dismiss()}} }
            Text("Private, encrypted local storage · exact confirmed questions · employer-specific reuse").font(.system(size:12)).foregroundStyle(.secondary)
            if !error.isEmpty { Text(error).foregroundStyle(.orange) }
            PriorityControls(priorities:answerRows.map{priority($0)},level:$priorityLevel,focus:$priorityFocus)
            HSplitView {
                List(selection:$selected) { ForEach(visible) { a in VStack(alignment:.leading,spacing:5) {Text(a.question).fontWeight(.semibold);PriorityBadge(priority:priority(a),compact:true)
                    Text("\(a.status) · v\(a.revision) · \(a.scope)").font(.caption).foregroundStyle(.secondary);if a.personalReview {Text("Personal review on every application").font(.caption).foregroundStyle(.orange)} }.padding(.vertical,6).tag(a.id) } }.scrollContentBackground(.hidden).background(Theme.sidebar).frame(minWidth:220,idealWidth:270,maxWidth:340)
                VStack(alignment:.leading,spacing:12) {
                    TextField("Question or fact",text:$question).textFieldStyle(.roundedBorder)
                    TextEditor(text:$value).font(.system(size:13)).frame(minHeight:150).border(Color.secondary.opacity(0.2))
                    Picker("Reuse",selection:$scope) {Text("This application only").tag("application");Text("Confirmed profile fact").tag("profile")}.pickerStyle(.segmented)
                    if scope == "application" { Picker("Application",selection:$application) { Text("Choose…").tag("");ForEach((store.data ?? data)?.jobs ?? []) {j in Text("\(j.company) · \(j.title)").tag(j.id)} } }
                    Text("Editing creates a draft and invalidates confirmation. Sensitive answers require personal review even when confirmed. Different questions or employers are never treated as interchangeable.").font(.system(size:11)).foregroundStyle(.secondary)
                    if let a=current { Text(a.source).font(.caption).foregroundStyle(.secondary);if a.id.hasPrefix("profile-") {Text("Editing this verified field creates a draft. Confirming it updates the canonical profile; original Word masters remain unchanged.").font(.caption).foregroundStyle(.secondary)} }
                    HStack {
                        Button("New answer") {selected=nil;question="";value="";scope=jobID == nil ? "profile":"application";application=jobID ?? ""}
                        Button("Save draft") { Task {var input:[String:Any]=["question":question,"value":value,"scope":scope];if let a=current {input["id"]=a.id;input["revision"]=a.revision};_ = await store.action(["answer-save",centerJSON(input),scope == "application" ? application:""]);await reload()} }.disabled(question.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (scope == "application" && application.isEmpty))
                        Button("Confirm reviewed revision") {if let a=current {Task {_ = await store.action(["answer-confirm",a.id,String(a.revision)]);await reload()}}}.disabled(current == nil || current?.status == "confirmed" || current?.value != value || current?.question != question || current?.scope != scope || (scope == "application" && current?.jobId != application))
                    }
                    Spacer()
                }.padding(.leading,14).frame(minWidth:400)
            }
            Text("Encryption uses an owner-only local key. macOS account and disk protections still matter. Answer values are loaded into app memory, not written into the dashboard snapshot.").font(.system(size:10)).foregroundStyle(.secondary)
        }.padding(22).task {application=jobID ?? "";scope=jobID == nil ? "profile":"application";await reload()}.onChange(of:selected){editSelection()}
    }
}

struct InternshipCalendarView: View {
    @EnvironmentObject var store: Store
    var data: AppData
    @State private var month=Date()
    private var dated:[ReadinessEntry] {(data.center?.calendar ?? []).filter{$0.deadline != nil}}
    var body: some View {
        ScrollView {VStack(alignment:.leading,spacing:16) {
            HStack {Text("Internship deadline calendar").font(.system(size:25,weight:.bold));Spacer();Button("Export advertised deadlines…") {Task {let r=await store.action(["center-calendar"]);if r.ok,let path=r.path {let panel=NSSavePanel();panel.nameFieldStringValue="Internship-deadlines.ics";if panel.runModal() == .OK,let dest=panel.url {do {if FileManager.default.fileExists(atPath:dest.path){try FileManager.default.removeItem(at:dest)};try FileManager.default.copyItem(at:URL(fileURLWithPath:path),to:dest)}catch{store.flash(error.localizedDescription)}}}}} }
            Text("Explicit dated deadlines only. Open-ended or missing dates remain in the clarification list. Verify the employer's closing time and timezone.").font(.system(size:12)).foregroundStyle(.secondary)
            HStack {Button("Previous month"){month=Calendar.current.date(byAdding:.month,value:-1,to:month) ?? month};Text(month.formatted(.dateTime.month(.wide).year())).font(.headline);Button("Next month"){month=Calendar.current.date(byAdding:.month,value:1,to:month) ?? month}}
            let prefix=centerDateKey(month,format:"yyyy-MM")
            let rows=dated.filter{($0.deadline ?? "").hasPrefix(prefix)}
            if rows.isEmpty {Card {Text("No advertised deadlines captured for this month.").foregroundStyle(.secondary)}}
            ForEach(rows){e in if let j=data.jobs.first(where:{$0.id == e.jobId}) {Card {VStack(alignment:.leading,spacing:8){Text("\(e.deadline ?? "") · \(j.company)").font(.headline);Text(j.title);Text("Start: \(j.start ?? "Not advertised") · \(j.salaryText)").font(.caption).foregroundStyle(.secondary);Button("Verify employer deadline"){store.open(j.url)}}}}}
            Card {VStack(alignment:.leading,spacing:10){SectionHeader(title:"Deadline clarification",subtitle:"\((data.center?.calendar ?? []).filter{$0.deadline == nil}.count) opportunities without an exact captured date");ForEach(Array((data.center?.calendar ?? []).filter{$0.deadline == nil}.prefix(60))) {e in if let j=data.jobs.first(where:{$0.id == e.jobId}) {HStack {VStack(alignment:.leading){Text("\(j.company) · \(j.title)");Text("Deadline: \(j.deadline ?? "Not advertised") · Start: \(j.start ?? "Not advertised")").font(.caption).foregroundStyle(.secondary)};Spacer();Button("Posting"){store.open(j.url)}}}}}}
        }.padding(22)}
    }
}

struct SkillsIntelligenceView: View {
    var data: AppData
    @State private var category="All"
    @State private var industry="All"
    var body: some View {
        ScrollView { if let s=data.center?.skills {VStack(alignment:.leading,spacing:16) {
            SkillDevelopmentView(data:data)
            Text("Skills Intelligence").font(.system(size:25,weight:.bold))
            Text("\(s.denominator) unique captured descriptions / \(s.total) opportunities · no simulated demand").font(.system(size:12)).foregroundStyle(.secondary)
            HStack {Picker("Category",selection:$category){ForEach(["All","Language","Platform","Method","Certification","Education"],id:\.self){Text($0)}};Picker("Industry",selection:$industry){Text("All");ForEach(Array(Set(s.rows.flatMap{$0.industries})).sorted(),id:\.self){Text($0)}}}
            ForEach(s.rows.filter{(category == "All" || $0.category == category) && (industry == "All" || $0.industries.contains(industry))}) {r in Card {VStack(alignment:.leading,spacing:10){
                HStack {Text(r.label).font(.headline);Text(r.category).font(.caption).foregroundStyle(.secondary);Spacer();Text("\(industry == "All" ? r.count : r.industryMentions?.first(where: {$0.label == industry})?.count ?? 0) / \(industry == "All" ? s.denominator : s.industryCounts?.first(where: {$0.label == industry})?.count ?? 0) descriptions").monospacedDigit()}
                Text(r.documented ? "Documented in verified CV" : "Not documented / requires confirmation").foregroundStyle(r.documented ? .green:.orange)
                DisclosureGroup("Source evidence and industries") {Text(r.evidence).font(.caption).textSelection(.enabled);Text(r.industries.joined(separator:", ")).font(.caption);ForEach(r.examples.indices,id:\.self){i in VStack(alignment:.leading){Link(r.examples[i].company,destination:URL(string:r.examples[i].url) ?? dashboardBase);Text(r.examples[i].excerpt).font(.caption).textSelection(.enabled);if let job=data.jobs.first(where:{$0.url==r.examples[i].url}){CandidateMatchButton(job:job)}}}}
                if let months=r.monthlyMentions,!months.isEmpty && industry=="All" {DisclosureGroup("Observed mentions by posting month"){ForEach(months){m in HStack{Text(m.month);Spacer();Text("\(m.mentions) / \(m.sample) captured descriptions").monospacedDigit()}.font(.caption)};Text("Only captured descriptions with an advertised posting date. A changing source mix can change observed rates.").font(.caption).foregroundStyle(Theme.muted)}}
                Text(r.recommendation).font(.system(size:12)).foregroundStyle(.secondary)
            }}}
            Text(s.notes).font(.system(size:11)).foregroundStyle(.secondary)
        }.padding(22)}}
    }
}

struct InterviewWorkspace: View {
    @EnvironmentObject var store: Store
    let job: Job
    @State private var package: InterviewPackage?
    @State private var question=""
    @State private var response=""
    @State private var draft=""
    @State private var due=""
    @State private var error=""
    func reload() async {
        let r=await runNode(["local/tools/app-action.mjs","center-interview",job.id])
        if r.code == 0,let p=try? JSONDecoder().decode(InterviewPackage.self,from:Data(r.out.utf8)) {package=p;if question.isEmpty{question=p.questions.first?.question ?? ""};draft=p.followup.draft;due=p.followup.due;error=""}else{error="Interview workspace could not be loaded."}
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text("\(job.company) · interview preparation").font(.title2.bold())
            Text(job.title).foregroundStyle(.secondary)
            if !error.isEmpty {Text(error).foregroundStyle(.orange)}
            InterviewPreparationPanel(job:job)
            if let p=package {
                Card {VStack(alignment:.leading,spacing:9){SectionHeader(title:"Employer and position research",subtitle:"Captured posting only; independently verify employer claims");Text(p.employerSummary).font(.system(size:12)).textSelection(.enabled);Button("Original employer source"){store.open(p.source)}}}
                Card {VStack(alignment:.leading,spacing:10){SectionHeader(title:"Question bank and mock interview",subtitle:"Practice questions · not confirmed employer questions · no model call");Picker("Practice question",selection:$question){ForEach(p.questions){q in Text("\(q.category) · \(q.question)").tag(q.question)}};Text(question).font(.headline);Text(p.star).font(.system(size:12)).foregroundStyle(.secondary);TextEditor(text:$response).frame(minHeight:170).border(Color.secondary.opacity(0.2));HStack{Button("Save practice and self-review rubric"){Task{_ = await store.action(["center-practice",job.id,centerJSON(["question":question,"answer":response])]);await reload()}}.disabled(response.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty);Button("Next question"){if let i=p.questions.firstIndex(where:{$0.question == question}),!p.questions.isEmpty{question=p.questions[(i+1)%p.questions.count].question;response=""}}};DisclosureGroup("Verified candidate evidence"){ForEach(p.evidence,id:\.self){Text($0).font(.caption).textSelection(.enabled)}};ForEach(p.practice.suffix(5)){turn in DisclosureGroup("\(Fmt.short(turn.at)) · \(turn.question)"){Text(turn.answer).textSelection(.enabled);Text(turn.feedback).font(.caption).foregroundStyle(.secondary)}}}}
                Card {VStack(alignment:.leading,spacing:10){SectionHeader(title:"Source-backed STAR drafts",subtitle:"Original CV evidence; missing context stays explicitly blank");ForEach(p.starDrafts ?? []) {story in DisclosureGroup(story.title) {Text("Situation: \(story.situation)\nTask: \(story.task)\nAction: \(story.action)\nResult: \(story.result)").font(.system(size:12)).textSelection(.enabled);Text(story.source).font(.caption).foregroundStyle(.secondary);Button("Practice this story") {question="Discuss this portfolio project: \(story.title)";response="Situation: \(story.situation)\nTask: \(story.task)\nAction: \(story.action)\nResult: \(story.result)"}}}}}
                Card {VStack(alignment:.leading,spacing:10){HStack{Text("Follow-up priority").font(.system(size:12,weight:.semibold));Spacer();PriorityBadge(priority:job.actionPriority)};SectionHeader(title:"Correspondence and follow-up",subtitle:"Private local draft and in-app reminder · no mailbox access or sending");TextField("Follow-up date · YYYY-MM-DD",text:$due).textFieldStyle(.roundedBorder);TextEditor(text:$draft).frame(minHeight:130).border(Color.secondary.opacity(0.2));HStack{Button("Create editable follow-up draft"){draft="Hello,\n\nI am following up regarding the \(job.title) position at \(job.company). Could you share any updates on the hiring timeline? Please let me know if additional information would be useful.\n\nThank you,"};Button("Save reminder and draft"){Task{_ = await store.action(["center-followup",job.id,centerJSON(["due":due,"draft":draft])]);await reload()}};Button("Copy draft"){NSPasteboard.general.clearContents();NSPasteboard.general.setString(draft,forType:.string)}};Text("Reminders appear in this workspace and the review queue when due. Existing email suggestions still require your approval.").font(.caption).foregroundStyle(.secondary)}}
            }
        }.task(id:job.id){package=nil;question="";response="";await reload()}
    }
}

import SwiftUI

struct PriorityBadge: View {
    var priority: ActionPriority?
    var compact=false
    var body:some View {let tone=PriorityTone(priority?.level ?? "normal");HStack(spacing:5){Image(systemName:tone.symbol).font(.system(size:compact ? 7:9,weight:.semibold));Text(tone.label).font(.system(size:compact ? 10:11,weight:.semibold))}.padding(.horizontal,9).padding(.vertical,5).foregroundStyle(tone.color).background(tone.color.opacity(0.10),in:Capsule()).overlay(Capsule().strokeBorder(tone.color.opacity(0.25))).help(priority?.reason ?? "Action urgency is separate from qualification and approval.").accessibilityLabel("\(tone.label) priority. \(priority?.reason ?? "")")}
}
func matchesPriority(_ p:ActionPriority?,level:String,focus:String)->Bool {
    let priority=p?.level ?? "normal"
    guard level=="All"||priority==level else{return false}
    switch focus {case "Urgent":return p?.level=="critical";case "Needs documents":return p?.facets.contains("documents")==true;case "Screening answers":return p?.facets.contains("screening")==true;case "Deadline soon":return p?.facets.contains("deadline")==true;case "Internship":return p?.facets.contains("internship")==true;case "Follow-ups":return p?.facets.contains("followup")==true;default:return true}
}
struct PriorityControls:View {
    var priorities:[ActionPriority]
    @Binding var level:String
    @Binding var focus:String
    var body:some View {VStack(alignment:.leading,spacing:12){
        WrappingControls(spacing:8){Button{level="All"}label:{Text("All \(priorities.count)").font(.system(size:11,weight:.semibold)).padding(.horizontal,11).padding(.vertical,8).background(level=="All" ? Theme.blue.opacity(0.16):Theme.card,in:Capsule()).overlay(Capsule().strokeBorder(level=="All" ? Theme.blue.opacity(0.5):Theme.border))}.buttonStyle(.plain)
            ForEach(PriorityTone.all){tone in let count=priorities.filter{$0.level==tone.level}.count;Button{level=level==tone.level ? "All":tone.level}label:{HStack(spacing:6){Circle().fill(tone.color).frame(width:6,height:6);Text(tone.label);Text("\(count)").monospacedDigit().foregroundStyle(tone.color)}.font(.system(size:11,weight:.medium)).padding(.horizontal,10).padding(.vertical,8).background(level==tone.level ? tone.color.opacity(0.12):Color.clear,in:Capsule()).overlay(Capsule().strokeBorder(level==tone.level ? tone.color.opacity(0.6):Theme.border.opacity(0.5)))}.buttonStyle(.plain)}
            Menu{Text("Action urgency — never a qualification score");Text("Critical: deadline ≤2 days or dated overdue follow-up");Text("High: deadline ≤7 days, ready package or important review");Text("Medium: evaluated opportunity with outstanding tasks");Text("Normal: discovery and initial review");Text("Backlog: deferred, unavailable or completed records")}label:{Image(systemName:"info.circle").foregroundStyle(.secondary)}.menuStyle(.borderlessButton).fixedSize().help("Priority legend")
        }
        WrappingControls(spacing:7){ForEach(["All tasks","Urgent","Needs documents","Screening answers","Deadline soon","Internship","Follow-ups"],id:\.self){tag in Button{focus=focus==tag ? "All tasks":tag}label:{Text(tag).font(.system(size:10,weight:.medium)).padding(.horizontal,10).padding(.vertical,6).foregroundStyle(focus==tag ? Theme.blue:Color.secondary).background(focus==tag ? Theme.blue.opacity(0.08):Color.clear,in:RoundedRectangle(cornerRadius:6))}.buttonStyle(.plain)}}
    }}
}
struct OpportunityQueueCard:View {
    let job:Job
    var entry:ReadinessEntry?
    var selected=false
    var action:()->Void
    @State private var hover=false
    @AppStorage("displayDensity",store:Theme.shared) private var density="Comfortable"
    private var layout:DisplayDensity {DisplayDensity(rawValue:density) ?? .comfortable}
    private var priority:ActionPriority? {job.actionPriority}
    var body:some View {Button(action:action){VStack(alignment:.leading,spacing:layout.spacing){
        HStack(spacing:10){LogoView(company:job.company,size:30);Text(job.company).font(.system(size:13,weight:.semibold)).lineLimit(1);Spacer(minLength:3);PriorityBadge(priority:priority)}
        Text(job.title).font(.system(size:16,weight:.semibold)).tracking(-0.25).lineLimit(2).frame(height:40,alignment:.topLeading).frame(maxWidth:.infinity,alignment:.leading)
        WrappingControls(spacing:7){WorkplaceBadge(job:job);RemoteEligibilityBadge(job:job);Text(job.category ?? "Type unavailable").font(.system(size:10,weight:.medium)).foregroundStyle(Theme.muted)}
        HStack(alignment:.top){fact("Compensation",job.salaryText == "—" ? "Not advertised":job.salaryText);Spacer();fact("Saved evaluation",job.score.map{String(format:"%.1f / 5",$0)} ?? "Not evaluated")}
        HStack(alignment:.top){fact("Deadline",job.deadline ?? "Not advertised");Spacer();fact("Start",job.start ?? "Not advertised")}
        Text("Experience: \(job.experienceRequirement ?? "Not extracted — review posting")").font(.system(size:11)).foregroundStyle(Theme.muted).lineLimit(2)
        HStack{Text(entry?.ready==true ? "Ready for final handoff":"\(job.workflow?.tasks.count ?? entry?.blockers.count ?? 0) outstanding tasks").font(.system(size:11,weight:.medium));Spacer();Text(job.workflow?.stage ?? job.displayStatus).font(.system(size:10)).foregroundStyle(Theme.muted)}
        Spacer(minLength:0)
        HStack(spacing:7){Image(systemName:"arrow.turn.down.right");Text(priority?.nextAction ?? "Review opportunity").lineLimit(2);Spacer(minLength:0);Image(systemName:"chevron.right")}.font(.system(size:11,weight:.semibold)).foregroundStyle(priority?.tint ?? Theme.blue).padding(.top,3)
    }.padding(layout.padding).padding(.leading,4).frame(minHeight:layout.cardHeight,maxHeight:layout.cardHeight,alignment:.topLeading).background(selected ? Theme.blue.opacity(0.075):hover ? Theme.elevated:Theme.card,in:RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).strokeBorder(selected ? Theme.blue.opacity(0.65):hover ? Theme.border:Theme.border.opacity(0.65))).overlay(alignment:.leading){RoundedRectangle(cornerRadius:3).fill(priority?.tint ?? Theme.blue).frame(width:3).padding(.vertical,15)}.contentShape(RoundedRectangle(cornerRadius:14))}.buttonStyle(.plain).overlay(alignment:.bottomLeading){CandidateMatchButton(job:job).padding(.leading,22).padding(.bottom,55)}.onHover{hover=$0}.animation(.easeOut(duration:0.16),value:hover).accessibilityElement(children:.contain)}
    private func fact(_ label:String,_ value:String)->some View {VStack(alignment:.leading,spacing:3){Text(label).font(.system(size:10)).foregroundStyle(Theme.muted);Text(value).font(.system(size:12,weight:.medium)).lineLimit(1)}.frame(maxWidth:.infinity,alignment:.leading)}
}

struct DashboardActionPanel:View {
    let data:AppData
    var open:()->Void
    private var active:[Job] {data.jobs.filter{$0.workflow?.reviewQueue==true}}
    private var next:Job? {active.sorted{($0.actionPriority?.rank ?? 2)>($1.actionPriority?.rank ?? 2)}.first}
    var body:some View {ViewThatFits(in:.horizontal){HStack(alignment:.top,spacing:28){nextMove;Rectangle().fill(Theme.border).frame(width:1);prioritySummary}.frame(minWidth:850);VStack(alignment:.leading,spacing:20){nextMove;Divider();prioritySummary}}.padding(19).background(LinearGradient(colors:[Theme.blue.opacity(0.10),Theme.card],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Theme.blue.opacity(0.23)))}
    private var nextMove:some View {VStack(alignment:.leading,spacing:13){HStack{Text("YOUR NEXT MOVE").font(.system(size:9,weight:.semibold)).tracking(1.7).foregroundStyle(Theme.blue);Spacer();if let next{PriorityBadge(priority:next.actionPriority)}};Text(next?.actionPriority?.nextAction ?? "Review your opportunity workspace").font(.system(size:23,weight:.semibold)).tracking(-0.6);Text(next.map{$0.company+"  ·  "+$0.title} ?? "Discover opportunities and keep every application in one space.").font(.system(size:12)).foregroundStyle(.secondary).lineLimit(2);Button("Open review queue",systemImage:"arrow.up.right"){open()}.buttonStyle(.borderedProminent).controlSize(.small)}.frame(maxWidth:.infinity,alignment:.leading)}
    private var prioritySummary:some View {VStack(alignment:.leading,spacing:14){Text("ACTION PRIORITIES").font(.system(size:9,weight:.semibold)).tracking(1.7).foregroundStyle(.secondary);HStack(spacing:19){ForEach(PriorityTone.all){tone in VStack(alignment:.leading,spacing:5){Text("\(active.filter{$0.actionPriority?.level==tone.level}.count)").font(.system(size:24,weight:.semibold)).monospacedDigit().foregroundStyle(tone.color);HStack(spacing:4){Circle().fill(tone.color).frame(width:5,height:5);Text(tone.label).font(.system(size:9)).foregroundStyle(.secondary)}}}};Text("Urgency guides attention. Eligibility and approval remain separate.").font(.system(size:10)).foregroundStyle(Theme.muted).fixedSize(horizontal:false,vertical:true)}.frame(maxWidth:.infinity,alignment:.leading)}
}

func taskPriority(_ level:String,reason:String,next:String,facets:[String]=[])->ActionPriority {let tone=PriorityTone(level);return ActionPriority(level:level,label:tone.label,rank:tone.rank,color:"",reason:reason,nextAction:next,facets:facets,readinessUnchanged:true)}

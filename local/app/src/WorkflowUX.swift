import SwiftUI

enum DisplayDensity:String,CaseIterable,Identifiable {case compact="Compact",comfortable="Comfortable",spacious="Spacious";var id:String{rawValue};var spacing:CGFloat{self == .compact ? 8:self == .spacious ? 16:11};var padding:CGFloat{self == .compact ? 13:self == .spacious ? 22:17};var cardHeight:CGFloat{self == .compact ? 350:self == .spacious ? 460:400}}
struct DensityPicker:View {
    @AppStorage("displayDensity",store:Theme.shared) private var density="Comfortable"
    var body:some View {Picker("Display density",selection:$density){ForEach(DisplayDensity.allCases){Text($0.rawValue).tag($0.rawValue)}}.help("Adjust opportunity card spacing across ApplySpace")}
}
struct ApplicationPipeline:View {
    var data:AppData;var open:(String)->Void
    var body:some View {Card(padding:18){VStack(alignment:.leading,spacing:12){SectionHeader(title:"Application pipeline",subtitle:"Current stages · each opportunity counted once · select a stage to inspect its records")
        let stages=data.workflowIntelligence?.pipeline ?? []
        let maximum=max(1,stages.map(\.count).max() ?? 1)
        ForEach(Array(stages.enumerated()),id:\.element.id){i,p in Button{open(p.id)}label:{HStack(spacing:12){Text(p.label).font(.system(size:12,weight:.medium)).frame(width:105,alignment:.leading);GeometryReader{g in ZStack(alignment:.leading){Capsule().fill(Theme.border.opacity(0.4));if p.count>0{Capsule().fill(color(i)).frame(width:max(4,g.size.width*CGFloat(p.count)/CGFloat(maximum)))}}}.frame(height:9);Text("\(p.count)").font(.system(size:13,weight:.semibold)).monospacedDigit().frame(width:35,alignment:.trailing);Image(systemName:"chevron.right").font(.system(size:9)).foregroundStyle(Theme.muted)}.contentShape(Rectangle())}.buttonStyle(.plain).help(p.definition)}
        WrappingControls{ForEach(["active","stage:Rejected","stage:Withdrawn","stage:Archived"],id:\.self){id in if let p=data.population(id){Button("\(p.label) · \(p.count)"){open(id)}.font(.system(size:11)).help(p.definition)}}}
    }}}
    private func color(_ i:Int)->Color {[Theme.muted,Theme.blue,.purple,.yellow,.cyan,.orange,.green][i%7]}
}
struct RemoteEligibilityBadge:View {
    var job:Job
    var body:some View {let r=job.remoteEligibility;let state=r?.state ?? "unknown";Pill(text:r?.label ?? "Remote eligibility unknown",color:state=="verified" ? .green:state=="ineligible" ? .red:state=="unverified" ? .orange:Theme.muted,symbol:state=="verified" ? "checkmark.seal":state=="ineligible" ? "xmark.circle":state=="unverified" ? "exclamationmark.triangle":"questionmark.circle").help((r?.evidence ?? job.remote.text)+(r?.source.map{"\nSource: "+$0} ?? ""))}
}
struct ReadinessChecklist:View {
    var entry:ReadinessEntry;var navigate:(String)->Void
    var body:some View {VStack(alignment:.leading,spacing:8){ForEach(entry.checklist ?? []){item in Button{navigate(item.target)}label:{HStack(alignment:.top,spacing:9){Image(systemName:symbol(item.state)).foregroundStyle(tint(item.state)).frame(width:16);VStack(alignment:.leading,spacing:3){HStack{Text(item.label).font(.system(size:12,weight:.medium));Spacer();Text(item.state.replacingOccurrences(of:"-",with:" ").capitalized).font(.system(size:10)).foregroundStyle(tint(item.state))};Text(item.detail).font(.system(size:11)).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)};if item.state != "complete"&&item.state != "not-applicable"{Image(systemName:"arrow.up.right").font(.system(size:9)).foregroundStyle(Theme.blue)}}.padding(9).background(Theme.background.opacity(0.6),in:RoundedRectangle(cornerRadius:7)).contentShape(Rectangle())}.buttonStyle(.plain).help("Open \(item.label)")}}}
    private func symbol(_ s:String)->String {s=="complete" ? "checkmark.circle.fill":s=="blocked" ? "xmark.octagon":s=="not-applicable" ? "minus.circle":"circle"}
    private func tint(_ s:String)->Color {s=="complete" ? .green:s=="blocked" ? .red:s=="not-applicable" ? Theme.muted:.orange}
}

struct OpportunityRecordTable:View {
    var jobs:[Job];@Binding var selection:String?;var open:(String)->Void
    var body:some View {Table(jobs,selection:$selection){
        TableColumn("Employer / role"){job in VStack(alignment:.leading,spacing:3){Text(job.company).font(.system(size:12,weight:.semibold));Text(job.title).font(.system(size:11)).lineLimit(1);WorkplaceBadge(job:job);RemoteEligibilityBadge(job:job)}}.width(min:200,ideal:300)
        TableColumn("Stage"){job in Text(job.workflow?.stage ?? job.status).font(.system(size:11))}.width(min:85,ideal:110)
        TableColumn("Priority"){job in PriorityBadge(priority:job.actionPriority,compact:true)}.width(min:85,ideal:95)
        TableColumn("Fit / next action"){job in VStack(alignment:.leading,spacing:3){CandidateMatchButton(job:job);Text(job.score.map{String(format:"%.1f / 5 saved evaluation",$0)} ?? "No saved evaluation");Text(job.actionPriority?.nextAction ?? "Review opportunity").lineLimit(2)}.font(.system(size:11))}.width(min:160,ideal:210)
    }.contextMenu(forSelectionType:Job.ID.self){ids in if let id=ids.first{Button("Open application details"){open(id)}}}primaryAction:{ids in if let id=ids.first{open(id)}}.help("Select a row to inspect it; double-click to open details in a compact window")}
}

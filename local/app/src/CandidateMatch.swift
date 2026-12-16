import SwiftUI

func workplaceColor(_ kind:String)->Color {switch kind{case "remote":return Theme.blue;case "hybrid":return .purple;case "onsite":return .teal;default:return .gray}}
struct WorkplaceBadge:View {var job:Job;var body:some View{Pill(text:job.workplace?.label ?? "Unspecified",color:workplaceColor(job.workplace?.arrangement ?? "unspecified")).help(job.workplace?.evidence.map{$0.text}.joined(separator:"\n") ?? "Workplace arrangement not established")}}
struct CandidateMatchButton:View {
 var job:Job;@State private var show=false
 var body:some View{Button{show=true}label:{HStack(spacing:5){Image(systemName:"chart.bar.xaxis");Text(job.matchAnalysis?.score.map{"\($0)%"} ?? "Match analysis").monospacedDigit();if let a=job.matchAnalysis,a.coverage<100{Image(systemName:"info.circle").font(.caption)}}.font(.system(size:12,weight:.semibold)).foregroundStyle(Theme.blue)}.buttonStyle(.plain).help("Candidate Match Analysis — independent of saved fit and eligibility").accessibilityLabel("Candidate Match Analysis for \(job.title), \(job.matchAnalysis?.score.map{String($0)+" percent"} ?? "unscored")").sheet(isPresented:$show){CandidateMatchAnalysis(job:job)}}
}
struct CandidateMatchAnalysis:View {
 @AppStorage("displayDensity",store:Theme.shared) private var density="Comfortable"
 var job:Job;@Environment(\.dismiss) private var dismiss;@State private var analysis:CandidateAnalysis?;@State private var error="";@State private var busy=false;@State private var selected:MatchQualification?
 var body:some View{
  VStack(alignment:.leading,spacing:(DisplayDensity(rawValue:density) ?? .comfortable).spacing){
   HStack(alignment:.top){VStack(alignment:.leading,spacing:5){Text("Candidate Match Analysis").font(.title2.bold());Text(job.title).font(.headline);Text(job.company).foregroundStyle(.secondary)};Spacer();VStack(alignment:.trailing){Text(analysis?.score.map{"\($0)%"} ?? "—").font(.system(size:35,weight:.semibold)).foregroundStyle(Theme.blue);if let fit=analysis?.fitFive{Text(String(format:"%.2f / 5 evidence fit",fit)).font(.caption)}};Button("Done"){dismiss()}}
   ScrollView{
    if let a=analysis{VStack(alignment:.leading,spacing:18){
     Text(a.completeness+" · \(a.coverage)% of configured dimension weight has scoreable evidence").font(.callout).foregroundStyle(.secondary)
     ForEach(a.components){c in DisclosureGroup{
      VStack(alignment:.leading,spacing:9){Text(c.methodology);Text("Configured weight: \(Int((c.weight*100).rounded()))%").bold();Text(c.explanation);Text("Candidate evidence").bold();if c.candidateEvidence.isEmpty{Text("Not available in reviewed sources.").foregroundStyle(.secondary)};ForEach(Array(c.candidateEvidence.enumerated()),id:\.offset){_,s in Text(s).textSelection(.enabled)};Text("Employer evidence").bold();if c.employerEvidence.isEmpty{Text("Not explicitly captured.").foregroundStyle(.secondary)};ForEach(Array(c.employerEvidence.enumerated()),id:\.offset){_,s in Text(s).textSelection(.enabled)}}.font(.callout).padding(.vertical,8)
     }label:{VStack(alignment:.leading,spacing:8){HStack{Text(c.label);Spacer();Text(c.percent.map{"\($0)%"} ?? "Unknown").monospacedDigit()};ProgressView(value:Double(c.percent ?? 0),total:100).tint(Theme.blue).accessibilityLabel(c.label).accessibilityValue(c.percent.map{"\($0) percent"} ?? "Insufficient evidence")}}}
     Divider();Text("Matching qualifications").font(.headline).foregroundStyle(Theme.success)
     WrappingControls{ForEach(a.qualifications.filter{$0.status=="matched"}){q in Button(q.label){selected=q}.buttonStyle(.bordered).tint(Theme.success)}}
     if !a.qualifications.contains(where:{$0.status=="matched"}){Text("No verified matches established from the available sources.").foregroundStyle(.secondary)}
     Text("Potential skill gaps").font(.headline).foregroundStyle(Theme.warning)
     WrappingControls{ForEach(a.qualifications.filter{$0.status != "matched"}){q in Button(q.label+" · "+q.importance+" · "+q.status){selected=q}.buttonStyle(.bordered).tint(Theme.warning)}}
     Text("Unverified does not mean absent. Missing evidence is explicitly identified; verify mandatory requirements before proceeding.").font(.caption).foregroundStyle(.secondary)
     if let q=selected{Card{VStack(alignment:.leading,spacing:8){Text(q.label+" · "+q.importance+" · "+q.status).font(.headline);Text(q.candidateEvidence);ForEach(Array(q.employerEvidence.enumerated()),id:\.offset){_,s in Text(s).textSelection(.enabled)};Text(q.recommendation).foregroundStyle(.secondary);Text("Skills Intelligence contains learning recommendations and captured posting examples.").font(.caption)}}}
     Card{VStack(alignment:.leading,spacing:10){Text("Workplace & geographic alignment").font(.headline);HStack{Pill(text:a.workplace.label,color:workplaceColor(a.workplace.arrangement));Text(a.geography.alignment.capitalized).foregroundStyle(a.geography.alignment=="excluded" ? Theme.danger:Theme.blue);Spacer();Text(a.geography.label).foregroundStyle(a.geography.state=="verified" ? Theme.success:a.geography.state=="ineligible" ? Theme.danger:Theme.warning)};Text("Employer location: "+(job.location ?? "Not advertised"));if let office=a.workplace.officeLocation{Text("Office: "+office)};Text("Office attendance: "+(a.workplace.officeAttendance ?? "Not advertised"));ForEach(Array(a.geography.reasons.enumerated()),id:\.offset){_,s in Text(s)};ForEach(Array(a.workplace.geographicRestrictions.enumerated()),id:\.offset){_,s in Text(s).foregroundStyle(.secondary)};DisclosureGroup("Supporting employer workplace evidence"){ForEach(Array(a.workplace.evidence.enumerated()),id:\.offset){_,e in Text(e.field+": "+e.text).textSelection(.enabled)}}}}
     Text("Independent eligibility checks").font(.headline)
     ForEach(a.gates){g in HStack(alignment:.top){VStack(alignment:.leading,spacing:4){Text(g.name).bold();Text(g.detail).font(.caption).foregroundStyle(.secondary)};Spacer();Text(g.status.capitalized).font(.caption).foregroundStyle(g.status=="ineligible" ? .red:Theme.blue)}.padding(12).background(Theme.card,in:RoundedRectangle(cornerRadius:9))}
     DisclosureGroup("Methodology, versions & evaluation history"){
      VStack(alignment:.leading,spacing:8){Text("Evaluated: "+a.evaluatedAt);Text("Method: "+a.methodologyVersion);Text("Profile: "+String(a.profileVersion.prefix(16)));Text(a.profileSource);if let url=a.source{Text("Employer posting: "+url).textSelection(.enabled)};ForEach(a.history ?? []){h in Text(h.evaluatedAt+" · "+(h.score.map{String($0)+"%"} ?? "Unscored")+" · "+String(h.fingerprint.prefix(10)))};ForEach(a.limitations,id:\.self){Text($0)}}.font(.caption)
     }
    }.padding(.vertical,8)}else{ProgressView("Reading local candidate and employer evidence…")}
   }
   if !error.isEmpty{Text(error).foregroundStyle(Theme.warning)}
   HStack{Text("Professional fit is separate from workplace restrictions and priority.").font(.caption).foregroundStyle(.secondary);Spacer();Button(busy ? "Evaluating…":"Re-evaluate locally"){Task{await evaluate()}}.disabled(busy)}
  }.padding((DisplayDensity(rawValue:density) ?? .comfortable).padding).frame(minWidth:620,idealWidth:780,maxWidth:960,minHeight:440,idealHeight:720).background(Theme.background).onAppear{analysis=job.matchAnalysis}.task{if !SnapshotCapture.active{await evaluate()}}
 }
 @MainActor private func evaluate()async{busy=true;defer{busy=false};let r=await runNode(["local/tools/match-action.mjs",job.id]);if r.code==0,let data=r.out.data(using:.utf8),let a=try? JSONDecoder().decode(CandidateAnalysis.self,from:data){analysis=a;error=""}else{error="Local analysis could not be refreshed. Previous results and history remain preserved."}}
}
struct WorkplaceFilter:View{
 @Binding var selections:String
 private var selected:Set<String>{Set(selections.split(separator:",").map(String.init))}
 var body:some View{WrappingControls(spacing:7){Text("Workplace").font(.caption).foregroundStyle(.secondary);Button("All"){selections=""}.tint(selected.isEmpty ? Theme.blue:.gray);ForEach(["remote","hybrid","onsite","unspecified"],id:\.self){kind in Button{var s=selected;if s.contains(kind){s.remove(kind)}else{s.insert(kind)};selections=s.sorted().joined(separator:",")}label:{Label(["remote":"Remote","hybrid":"Hybrid","onsite":"On-site","unspecified":"Unspecified"][kind]!,systemImage:selected.contains(kind) ? "checkmark.circle.fill":"circle")}.tint(workplaceColor(kind)).opacity(selected.isEmpty||selected.contains(kind) ? 1:0.6).accessibilityLabel("Filter "+kind).accessibilityValue(selected.contains(kind) ? "Selected":"Not selected")}}.buttonStyle(.bordered).font(.caption)}
}
func matchesWorkplace(_ job:Job,_ filter:String)->Bool{filter.isEmpty||filter.split(separator:",").contains(Substring(job.workplace?.arrangement ?? "unspecified"))}
struct MatchFilterControls:View {
 @Binding var metric:String;@Binding var minimum:Double;@Binding var completeness:String;@Binding var eligibility:String
 var body:some View{Menu("Match filters"){
 Picker("Dimension",selection:$metric){ForEach(["Overall","skills","education","experience","industry","objectives"],id:\.self){Text($0.capitalized)}}
 Picker("Minimum evidence match",selection:$minimum){ForEach([0.0,25,50,75,90],id:\.self){Text($0==0 ? "Any score":"At least \(Int($0))%").tag($0)}}
 Picker("Evidence completeness",selection:$completeness){ForEach(["All","Complete","Preliminary","Unscored"],id:\.self){Text($0)}}
 Picker("Geographic eligibility",selection:$eligibility){ForEach(["All","verified","unverified","ineligible","unknown"],id:\.self){Text($0.capitalized)}}
 Button("Clear match filters"){metric="Overall";minimum=0;completeness="All";eligibility="All"}
 }.help("Filter evidence match, individual dimensions, completeness and geographic eligibility")}
}
func matchesCandidate(_ job:Job,metric:String,minimum:Double,completeness:String,eligibility:String)->Bool{
 let a=job.matchAnalysis;let score=metric=="Overall" ? a?.score:a?.components.first{$0.name==metric}?.percent
 if minimum>0 && Double(score ?? -1)<minimum{return false}
 if completeness=="Complete" && a?.coverage != 100{return false}
 if completeness=="Preliminary" && (a?.coverage ?? 0)==100{return false}
 if completeness=="Unscored" && a?.score != nil{return false}
 return eligibility=="All" || job.workplaceAssessment?.state==eligibility
}

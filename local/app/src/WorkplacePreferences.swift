import SwiftUI

struct WorkplaceLocationWire:Codable {var country:String;var region:String;var city:String;var postal:String;var latitude:Double?;var longitude:Double?}
struct WorkplacePreferencesWire:Codable {var arrangements:[String:String];var locations:[WorkplaceLocationWire];var maxCommuteKm:Double?;var relocate:Bool;var nationwideRemote:Bool;var internationalRemote:Bool}
struct WorkplaceLocationDraft:Identifiable {var id=UUID();var country="United States";var region="";var city="";var postal="";var latitude="";var longitude=""}
struct WorkplaceDraft {
 var arrangements=["remote":"preferred","hybrid":"acceptable","onsite":"acceptable"]
 var locations=[WorkplaceLocationDraft()];var distance="";var unit="km";var relocate=false;var nationwideRemote=true;var internationalRemote=false
 init(){}
 init(_ wire:WorkplacePreferencesWire){arrangements=wire.arrangements;locations=wire.locations.map{l in WorkplaceLocationDraft(country:l.country,region:l.region,city:l.city,postal:l.postal,latitude:l.latitude.map{String($0)} ?? "",longitude:l.longitude.map{String($0)} ?? "")};distance=wire.maxCommuteKm.map{String($0)} ?? "";relocate=wire.relocate;nationwideRemote=wire.nationwideRemote;internationalRemote=wire.internationalRemote}
 func payload()throws->[String:Any]{
  func number(_ text:String,_ label:String)throws->Any {if text.trimmingCharacters(in:.whitespaces).isEmpty{return NSNull()};guard let value=Double(text),value.isFinite else{throw MailFailure(message:label+" must be a valid number or blank")};return value}
  let rows=try locations.map{l throws->[String:Any] in ["country":l.country,"region":l.region,"city":l.city,"postal":l.postal,"latitude":try number(l.latitude,"Latitude"),"longitude":try number(l.longitude,"Longitude")]}
  var maxDistance:Any=try number(distance,"Maximum commute");if let d=maxDistance as? Double{maxDistance=unit=="mi" ? d*1.609344:d}
  return ["version":1,"arrangements":arrangements,"locations":rows,"maxCommuteKm":maxDistance,"relocate":relocate,"nationwideRemote":nationwideRemote,"internationalRemote":internationalRemote]
 }
}
struct WorkplacePreferenceEditor:View {
 @Binding var draft:WorkplaceDraft
 var body:some View{
  VStack(alignment:.leading,spacing:16){
   Text("Workplace preferences").font(.title3.bold());Text("Choose preferred, acceptable or excluded arrangements. Workplace preference, geographic permission and professional fit are evaluated separately.").font(.callout).foregroundStyle(.secondary)
   ForEach(["remote","hybrid","onsite"],id:\.self){kind in HStack{Image(systemName:kind=="remote" ? "laptopcomputer":kind=="hybrid" ? "calendar":"building.2").foregroundStyle(workplaceColor(kind));Text(["remote":"Fully remote","hybrid":"Hybrid","onsite":"On-site"][kind]!).font(.headline);Spacer();Picker("Preference for "+kind,selection:Binding(get:{draft.arrangements[kind] ?? "acceptable"},set:{draft.arrangements[kind]=$0})){Text("Preferred").tag("preferred");Text("Acceptable").tag("acceptable");Text("Excluded").tag("excluded")}.labelsHidden().frame(width:170)}.padding(12).background(Theme.card,in:RoundedRectangle(cornerRadius:10))}
   Button("Open to all arrangements"){draft.arrangements=["remote":"acceptable","hybrid":"acceptable","onsite":"acceptable"]}
   Text("Preferred locations").font(.headline)
   ForEach($draft.locations){$location in VStack(alignment:.leading,spacing:8){HStack{Text("Location").font(.caption.bold());Spacer();if draft.locations.count>1{Button("Remove"){draft.locations.removeAll{$0.id==location.id}}.font(.caption)}};HStack{TextField("Country (full name)",text:$location.country);TextField("State / province",text:$location.region)};HStack{TextField("City",text:$location.city);TextField("ZIP / postal code",text:$location.postal)};DisclosureGroup("Coordinates for commute checks (optional)"){HStack{TextField("Latitude −90…90",text:$location.latitude);TextField("Longitude −180…180",text:$location.longitude)};Text("Use known residence coordinates. No location is sent to a geocoding service.").font(.caption).foregroundStyle(.secondary)}}.textFieldStyle(.roundedBorder).padding(12).background(Theme.card,in:RoundedRectangle(cornerRadius:10))}
   Button("Add preferred location"){draft.locations.append(WorkplaceLocationDraft())}.disabled(draft.locations.count>=20)
   HStack{TextField("Maximum commute (blank = no distance limit)",text:$draft.distance).textFieldStyle(.roundedBorder);Picker("Distance units",selection:$draft.unit){Text("km").tag("km");Text("miles").tag("mi")}.frame(width:110)}
   Text("Distance is a straight-line approximation, not a driving route or travel time. Missing employer or residence coordinates require review; a ZIP code alone does not establish distance.").font(.caption).foregroundStyle(.secondary)
   Toggle("Willing to relocate",isOn:$draft.relocate)
   Toggle("Nationwide remote opportunities",isOn:$draft.nationwideRemote)
   Toggle("International remote opportunities",isOn:$draft.internationalRemote)
   Text("Remote scope does not establish employer permission, work authorization or time-zone availability. Only employer evidence can verify geographic eligibility.").font(.caption).foregroundStyle(.secondary)
  }
 }
}
struct WorkplaceSettingsView:View {
 @EnvironmentObject var store:Store;@Environment(\.dismiss) private var dismiss;@State private var draft=WorkplaceDraft();@State private var confirmed=false;@State private var busy=false;@State private var error="";@State private var loaded=false
 var body:some View{VStack(alignment:.leading,spacing:15){HStack{Text("Workplace & location preferences").font(.title2.bold());Spacer();Button("Done"){dismiss()}};ScrollView{WorkplacePreferenceEditor(draft:$draft)};if !error.isEmpty{Text(error).foregroundStyle(.orange)};Toggle("Apply these preferences to future searches and reviews; retain all saved opportunities and history",isOn:$confirmed).font(.callout);HStack{Spacer();Button(busy ? "Saving…":"Save preferences"){Task{await save()}}.buttonStyle(.borderedProminent).disabled(!loaded || !confirmed || busy)}}.padding(24).frame(width:690,height:660).background(Theme.background).task{let r=await runNode(["local/tools/profile-action.mjs","read"]);if let data=r.out.data(using:.utf8),let fields=try? JSONDecoder().decode([String:String].self,from:data),let raw=fields["workplaceJSON"]?.data(using:.utf8),let wire=try? JSONDecoder().decode(WorkplacePreferencesWire.self,from:raw){draft=WorkplaceDraft(wire);loaded=true}else{error="Current preferences could not be read. No changes were made."}}}
 @MainActor private func save()async{busy=true;defer{busy=false};do{guard let node=nodePath()else{throw MailFailure(message:"Node runtime unavailable")};let input:[String:Any]=["confirmed":true,"preferences":try draft.payload()];let result=try await MailProcessRunner().run(executable:node,args:[careerOpsRoot+"/local/tools/profile-action.mjs","save-workplace"],input:try JSONSerialization.data(withJSONObject:input),root:careerOpsRoot,timeout:20);let response=try JSONDecoder().decode(ActionResult.self,from:result.output);if response.ok{await store.regenerate();dismiss()}else{error=response.message}}catch{self.error=error.localizedDescription}}
}

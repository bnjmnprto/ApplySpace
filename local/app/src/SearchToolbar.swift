import SwiftUI
import AppKit

struct SearchRunProgress:Decodable {
    struct Stage:Decodable {var name:String}
    var startedAt:String?;var finishedAt:String?;var stoppedAt:String?;var completed:[String]?;var plan:[Stage]?;var error:String?;var step:String?
    func elapsed(now:Date,active:Bool)->String? {
        let f=ISO8601DateFormatter();f.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        guard let text=startedAt,let start=f.date(from:text) else{return nil}
        let end=active ? now:stoppedAt.flatMap{f.date(from:$0)} ?? finishedAt.flatMap{f.date(from:$0)} ?? now
        let seconds=max(0,Int(end.timeIntervalSince(start)));return seconds>=3600 ? String(format:"%dh %02dm",seconds/3600,seconds%3600/60):String(format:"%dm %02ds",seconds/60,seconds%60)
    }
}

/// Native window chrome only. No content inset, overlay, banner or reserved page area.
struct SearchWindowToolbar:ToolbarContent {
    @ObservedObject var store:Store
    @Binding var appearance:String
    @Binding var alwaysOnTop:Bool
    var body:some ToolbarContent {
        ToolbarItemGroup(placement:.primaryAction) {
            SearchActivityIndicator(status:store.control)
            Button {Task{await store.searchAction("search")}} label:{Label("Run Search",systemImage:"play.circle")}
                .labelStyle(.titleAndIcon).disabled(!store.control.canRun || store.controlBusy).tint(Theme.blue).help("Run one job discovery and evaluation cycle")
            Button(role:.destructive) {Task{await store.searchAction("stop")}} label:{Label("Stop Search",systemImage:"stop.circle")}
                .labelStyle(.titleAndIcon).disabled(!store.control.canStop).tint(.red).help("Stop every owned search worker; retain results and checkpoints (⌘.)")
            SearchToolbarOptions(store:store,appearance:$appearance,alwaysOnTop:$alwaysOnTop)
        }
    }
}
struct SearchActivityIndicator:View {
    var status:SearchControlStatus
    private var color:Color {status.status=="Stopping" || status.status=="Error" ? .red:status.status=="Paused" ? .orange:status.active ? Theme.blue:.secondary}
    var body:some View {HStack(spacing:5){Circle().fill(color).frame(width:6,height:6);Text(status.status).font(.system(size:11,weight:.medium)).foregroundStyle(.secondary)}.fixedSize().help([status.status,status.step,status.detail].compactMap{$0}.joined(separator:" · ")).accessibilityLabel("Search activity: "+status.status)}
}
struct SearchToolbarOptions:View {
    @ObservedObject var store:Store
    @Binding var appearance:String
    @Binding var alwaysOnTop:Bool
    @State private var showing=false
    var body:some View {
        Button {showing.toggle()}label:{Label("Search controls and progress",systemImage:"ellipsis.circle")}.help("Pause, resume, refresh, operating mode and search progress")
        .onReceive(NotificationCenter.default.publisher(for:SnapshotCapture.configurationNotification)){n in if SnapshotCapture.active,let c=n.object as? [String:String]{showing=c["searchOptions"]=="open"}}
        .popover(isPresented:$showing,arrowEdge:.bottom){
            ScrollView {VStack(alignment:.leading,spacing:15){
                HStack {Text("Search controls").font(.headline);Spacer();SearchActivityIndicator(status:store.control)}
                HStack {
                    Button("Pause Search",systemImage:"pause.fill"){Task{await store.searchAction("pause")}}.disabled(!store.control.canPause || store.controlBusy).tint(.orange)
                    Button("Resume Search",systemImage:"play.fill"){Task{await store.searchAction("resume")}}.disabled(!store.control.canResume || store.controlBusy).tint(Theme.blue)
                }.buttonStyle(.bordered)
                Button("Refresh Dashboard",systemImage:"arrow.clockwise"){Task{await store.regenerate()}}.help("Reload local records only; no network requests, search or AI")
                Picker("Operating mode",selection:Binding(get:{store.control.mode},set:{mode in Task{_ = await store.action(["mode",mode])}})){Text("On Demand").tag("on-demand");Text("On Launch").tag("on-launch");Text("Scheduled").tag("scheduled")}
                Divider()
                SearchProgressDetails(store:store)
                Button("View Automation",systemImage:"gearshape.2"){showing=false;NotificationCenter.default.post(name:.applySpaceShowAutomation,object:nil)}
                DisclosureGroup("Window options") {
                    Picker("Appearance",selection:$appearance){Text("System").tag("system");Text("Dark").tag("dark");Text("Light").tag("light")}
                    Toggle("Keep window on top",isOn:$alwaysOnTop)
                    Button("Open web dashboard"){store.open(dashboardBase.absoluteString)}
                }.font(.system(size:11))
            }.padding(18)}.frame(width:370).frame(maxHeight:540).background(Theme.background).tint(Theme.blue)
        }
    }
}
extension Notification.Name {static let applySpaceShowAutomation=Notification.Name("ApplySpaceShowAutomation")}
struct SearchProgressDetails:View {
    @ObservedObject var store:Store
    var body:some View {VStack(alignment:.leading,spacing:10){
        Text(store.control.step ?? "No search running").font(.system(size:12,weight:.medium)).fixedSize(horizontal:false,vertical:true)
        if let p=store.workflowProgress {
            TimelineView(.periodic(from:.now,by:1)){context in if let elapsed=p.elapsed(now:context.date,active:store.control.active){LabeledContent("Elapsed since start",value:elapsed).font(.caption)}}
            if let plan=p.plan,!plan.isEmpty {ProgressView(value:Double(p.completed?.count ?? 0),total:Double(plan.count)){Text("\(p.completed?.count ?? 0) of \(plan.count) stages completed").font(.caption)}}
            if let completed=p.completed,!completed.isEmpty {DisclosureGroup("Completed work"){ForEach(completed,id:\.self){Text($0).font(.caption).foregroundStyle(.secondary)}}}
            if let error=p.error,!error.isEmpty {Label(error,systemImage:"exclamationmark.circle").font(.caption).foregroundStyle(.red).fixedSize(horizontal:false,vertical:true)}
        }
        if let current=store.data?.automation?.evaluation,store.control.status=="Evaluating" {Text("\(current.done) evaluated · \(current.total) in the saved queue").font(.caption).foregroundStyle(.secondary)}
        if let detail=store.control.detail {Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
        HStack {Text("\(store.control.workerCount) owned workers").font(.caption).foregroundStyle(.secondary);Spacer();Button("Execution log"){store.openFile(careerOpsRoot+"/local/logs/workflow.log")}.font(.caption).disabled(!FileManager.default.fileExists(atPath:careerOpsRoot+"/local/logs/workflow.log"))}
    }}
}

/// Wraps compact controls at their intrinsic sizes instead of clipping or hiding them horizontally.
struct WrappingControls:Layout {
    var spacing:CGFloat=8
    func sizeThatFits(proposal:ProposedViewSize,subviews:Subviews,cache:inout ())->CGSize {
        let sizes=subviews.map{$0.sizeThatFits(.unspecified)}
        let natural=sizes.reduce(CGFloat(0)){$0+$1.width+spacing}
        guard let width=proposal.width,width.isFinite else{return CGSize(width:max(0,natural-spacing),height:sizes.map{$0.height}.max() ?? 0)}
        // Native windows probe a zero-width minimum before proposing their real content width.
        // A wrapping height at zero width would incorrectly make the whole window taller than its screen.
        if width<=1{return CGSize(width:sizes.map{$0.width}.max() ?? 0,height:sizes.map{$0.height}.max() ?? 0)}
        return layout(width:width,sizes:sizes).size
    }
    func placeSubviews(in bounds:CGRect,proposal:ProposedViewSize,subviews:Subviews,cache:inout ()) {
        let sizes=subviews.map{$0.sizeThatFits(.unspecified)},result=layout(width:bounds.width,sizes:sizes)
        for (i,point) in result.points.enumerated(){subviews[i].place(at:CGPoint(x:bounds.minX+point.x,y:bounds.minY+point.y),anchor:.topLeading,proposal:ProposedViewSize(width:min(sizes[i].width,bounds.width),height:sizes[i].height))}
    }
    private func layout(width:CGFloat,sizes:[CGSize])->(size:CGSize,points:[CGPoint]) {
        var x:CGFloat=0,y:CGFloat=0,row:CGFloat=0;var points:[CGPoint]=[]
        for size in sizes {let itemWidth=min(size.width,width);if x>0 && x+itemWidth>width {x=0;y+=row+spacing;row=0};points.append(CGPoint(x:x,y:y));x+=itemWidth+spacing;row=max(row,size.height)}
        return(CGSize(width:width,height:y+row),points)
    }
}

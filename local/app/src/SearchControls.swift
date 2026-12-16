import SwiftUI
import CryptoKit

/// The main app and monitor render the same locally persisted controller state.
struct SearchControlStrip: View {
    var status: SearchControlStatus
    var compact = false
    var busy = false
    var action: (String) -> Void
    var refresh: () -> Void
    private var statusColor: Color { status.status == "Error" || status.status == "Stopping" ? .red : status.status == "Paused" ? .orange : status.active ? Theme.blue : .secondary }
    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 9) {
            HStack(spacing: 8) {
                Circle().fill(statusColor).frame(width:7,height:7)
                Text(status.status).font(.system(size:compact ? 12:13,weight:.semibold)).foregroundStyle(statusColor)
                if !compact {Text(status.step ?? "Ready when you are").font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1)}
                Spacer(minLength: 5)
                Text(status.mode == "scheduled" ? "Scheduled" : status.mode == "on-launch" ? "On Launch" : "On Demand").font(.system(size:10,weight:.medium)).foregroundStyle(.secondary)
            }
            if compact {
                Grid(horizontalSpacing:8,verticalSpacing:8) {
                    GridRow { control("Run Search","play.fill",.blue,"search",status.canRun);control("Resume Search","playpause.fill",.blue,"resume",status.canResume) }
                    GridRow { control("Pause Search","pause.fill",.orange,"pause",status.canPause);control("Stop Search","stop.fill",.red,"stop",status.canStop) }
                }
                refreshButton.frame(maxWidth:.infinity)
            } else {
                HStack(spacing:8) {
                    control("Run Search","play.fill",.blue,"search",status.canRun)
                    control("Pause Search","pause.fill",.orange,"pause",status.canPause)
                    control("Resume Search","playpause.fill",.blue,"resume",status.canResume)
                    control("Stop Search","stop.fill",.red,"stop",status.canStop)
                    Spacer(minLength:0)
                    refreshButton
                }
            }
            if let detail=status.detail, !detail.isEmpty {
                Text(detail).font(.system(size:compact ? 10:11)).foregroundStyle(.secondary).lineLimit(compact ? 3:2).fixedSize(horizontal:false,vertical:true)
            }
        }.padding(compact ? 11:14)
        .background(Theme.sidebar.opacity(0.95),in:RoundedRectangle(cornerRadius:13))
        .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(Theme.border.opacity(0.75)))
    }
    private func control(_ label:String,_ symbol:String,_ color:Color,_ command:String,_ enabled:Bool)->some View {
        Button {action(command)} label: {
            Label(label,systemImage:symbol).font(.system(size:compact ? 10:11,weight:.semibold)).frame(maxWidth:compact ? .infinity:nil).padding(.horizontal,compact ? 5:9).padding(.vertical,8)
                .foregroundStyle(enabled ? (command == "pause" ? Color.orange:command == "stop" ? Color.red:Theme.blue):Color.secondary.opacity(0.5))
                .background((command == "pause" ? Color.orange:command == "stop" ? Color.red:Theme.blue).opacity(enabled ? 0.13:0.035),in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder((command == "pause" ? Color.orange:command == "stop" ? Color.red:Theme.blue).opacity(enabled ? 0.4:0.1)))
        }.buttonStyle(.plain).disabled(!enabled || (busy && command != "stop"))
        .help(command == "stop" ? "Stop and verify all search workers; keep results and checkpoints":command == "pause" ? "Suspend discovery; save unfinished evaluation output":command == "resume" ? "Continue saved work without repeating completed stages":"Run one discovery and evaluation cycle")
    }
    private var refreshButton: some View {
        Button(action:refresh) {Label("Refresh Dashboard",systemImage:"arrow.clockwise").font(.system(size:compact ? 10:11,weight:.medium)).padding(.horizontal,9).padding(.vertical,8).frame(maxWidth:compact ? .infinity:nil).foregroundStyle(.secondary).background(Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:8))}.buttonStyle(.plain).help("Reload locally saved records. No search, network requests or AI.")
    }
}

/// Saved Word edits are synchronized only when file bytes change, never by Refresh Dashboard.
/// This preserves document editing without repeatedly starting snapshot/renderer workers.
final class DocumentEditWatcher {
    private var observed:[String:String]=[:]
    func changed(root:String)->Bool {
        guard let raw=try? Data(contentsOf:URL(fileURLWithPath:root+"/local/app/documents.json")),let manifest=(try? JSONSerialization.jsonObject(with:raw)) as? [String:Any],let documents=manifest["documents"] as? [[String:Any]] else{return false}
        var changed=false
        for d in documents {
            guard let source=(d["editPath"] as? String) ?? (d["docx"] as? String),let expected=d["docxHash"] as? String else{continue}
            let path=source.hasPrefix("/") ? source:root+"/"+source
            guard let attrs=try? FileManager.default.attributesOfItem(atPath:path) else{continue}
            let fingerprint="\((attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0):\(attrs[.size] ?? 0)"
            if observed[path]==fingerprint{continue};observed[path]=fingerprint
            if let data=try? Data(contentsOf:URL(fileURLWithPath:path)),SHA256.hash(data:data).map({String(format:"%02x",$0)}).joined() != expected {changed=true}
        }
        return changed
    }
}

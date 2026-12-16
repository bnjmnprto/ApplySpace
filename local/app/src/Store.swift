import Foundation
import SwiftUI
import AppKit

/// Career-ops checkout root. The app lives in ~/Applications, so the root is configured, not derived.
let careerOpsRoot: String = Brand.root
let dashboardBase = URL(string: "http://127.0.0.1:3000")!

func nodePath() -> String? {
    [Bundle.main.resourceURL?.appendingPathComponent("Runtime/node").path, "/usr/local/bin/node", "/opt/homebrew/bin/node", "/usr/bin/node"].compactMap{$0}.first { FileManager.default.isExecutableFile(atPath: $0) }
}

struct ActionResult: Decodable { var ok: Bool; var message: String; var paused: Bool?; var detail: String?; var path: String? }

/// Runs a career-ops node script off the main thread.
func runNode(_ args: [String]) async -> (code: Int32, out: String) {
    await withCheckedContinuation { cont in
        DispatchQueue.global(qos: .userInitiated).async {
            guard let node = nodePath() else { cont.resume(returning: (127, "{\"ok\":false,\"message\":\"Node.js not found\"}")); return }
            let p = Process()
            p.executableURL = URL(fileURLWithPath: node)
            p.arguments = args.map { $0.hasSuffix(".mjs") && !$0.hasPrefix("/") ? (careerOpsRoot as NSString).appendingPathComponent($0) : $0 }
            p.currentDirectoryURL = URL(fileURLWithPath: careerOpsRoot)
            var env = ProcessInfo.processInfo.environment
            env["CAREER_OPS_ROOT"] = careerOpsRoot
            if let runtime=Bundle.main.resourceURL?.appendingPathComponent("Runtime") {
                let python=runtime.appendingPathComponent("python/bin/python3").path
                if FileManager.default.isExecutableFile(atPath:python){env["APPLYSPACE_PYTHON"]=python}
                if ApplySpaceWorkspace.portable {env["APPLYSPACE_PORTABLE"]="1";env["PATH"]=runtime.path+":"+(env["PATH"] ?? "")}
            }
            if ApplySpaceWorkspace.demo {env["APPLYSPACE_DEMO"]="1";env["NODE_OPTIONS"]=ApplySpaceWorkspace.demoNodeOptions(root:careerOpsRoot)}
            env["PATH"] = (Bundle.main.resourceURL?.appendingPathComponent("Runtime").path ?? "")+":/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + (env["PATH"] ?? "")
            p.environment = env
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
            let deadline=DispatchWorkItem{if p.isRunning{p.terminate();DispatchQueue.global().asyncAfter(deadline:.now()+1){if p.isRunning{Darwin.kill(p.processIdentifier,SIGKILL)}}}}
            DispatchQueue.global().asyncAfter(deadline:.now()+180,execute:deadline)
            do { try p.run() } catch { cont.resume(returning: (126, "{\"ok\":false,\"message\":\"\(error.localizedDescription)\"}")); return }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit();deadline.cancel()
            cont.resume(returning: (p.terminationStatus, String(data: data, encoding: .utf8) ?? ""))
        }
    }
}

enum WorkState: Equatable { case running(String), done(String), failed(String) }

@MainActor
final class Store: ObservableObject {
    @Published var control = SearchControlStatus.idle
    @Published var controlBusy = false
    @Published var workflowProgress:SearchRunProgress?
    private var lastProgressJSON=Data()
    @Published var data: AppData?
    @Published var loadError: String?
    @Published var toast: String?
    @Published var work: [String: WorkState] = [:]   // job id → evaluation / materials progress
    @Published var lastRefresh = Date()
    private var timer: Timer?
    private let documentEdits=DocumentEditWatcher()
    private var lastControlProbe = Date.distantPast
    private var lastJSON = Data()
    private var lastControlJSON = Data()
    private var regenerating = false
    private var watchers: [DispatchSourceFileSystemObject] = []

    init() {
        loadFile();loadControl()
        if SnapshotCapture.active {return}
        Task { _ = await runNode(["local/tools/app-action.mjs", "control-status"]);loadControl() }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.loadFile();self?.loadControl();self?.checkDocumentEdits() }
        }
        watch(["data", "reports", "output", "local/app", "local/mail-watch"])
    }

    var jsonURL: URL { URL(fileURLWithPath: careerOpsRoot).appendingPathComponent("local/app/data.json") }

    /// Re-run the zero-token data builder, then reload if the result changed.
    func regenerate() async {
        guard !regenerating else { return }; regenerating = true
        defer { regenerating = false }
        _ = await runNode(["local/tools/app-data.mjs", "--write", "--local-only"])
        loadFile();loadControl()
    }

    private func checkDocumentEdits() {
        if documentEdits.changed(root:careerOpsRoot){Task{_ = await runNode(["local/tools/app-action.mjs","document-sync"]);loadFile()}}
    }

    func loadControl() {
        if let raw=try? Data(contentsOf:URL(fileURLWithPath:careerOpsRoot+"/local/app/workflow.json")),raw != lastProgressJSON,let progress=try? JSONDecoder().decode(SearchRunProgress.self,from:raw){lastProgressJSON=raw;workflowProgress=progress}
        let path=URL(fileURLWithPath:careerOpsRoot+"/local/app/search-status.json")
        if let raw=try? Data(contentsOf:path),let value=try? JSONDecoder().decode(SearchControlStatus.self,from:raw){
            if raw != lastControlJSON {lastControlJSON=raw;control=value}
            if !SnapshotCapture.active,value.needsLivenessCheck,Date().timeIntervalSince(lastControlProbe)>5 {
                lastControlProbe=Date();Task{_ = await runNode(["local/tools/app-action.mjs","control-status"]);loadControl()}
            }
        }
    }

    func searchAction(_ command:String) async {
        controlBusy=true;defer{controlBusy=false};_ = await action([command]);loadControl()
    }

    func loadFile() {
        guard let raw = try? Data(contentsOf: jsonURL) else { loadError = "No data yet at \(jsonURL.path)"; return }
        guard raw != lastJSON else { return }
        lastRefresh = Date()
        do {
            let d = try JSONDecoder().decode(AppData.self, from: raw)
            lastJSON = raw
            withAnimation(.easeInOut(duration: 0.25)) { data = d }
            loadError = nil
        } catch { loadError = "Could not read data: \(error)" }
    }

    /// File-system watch: any write in the watched folders triggers a debounced regenerate.
    private var pending: DispatchWorkItem?
    private func watch(_ dirs: [String]) {
        for d in dirs {
            let path = (careerOpsRoot as NSString).appendingPathComponent(d)
            let fd = Darwin.open(path, O_EVTONLY)
            guard fd >= 0 else { continue }
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .extend], queue: .main)
            src.setEventHandler { [weak self] in
                guard let self else { return }
                MainActor.assumeIsolated {
                    if d == "local/app" { self.loadFile();self.loadControl(); return }  // our own output: just reload
                    self.pending?.cancel()
                    let item = DispatchWorkItem { [weak self] in Task { @MainActor in await self?.regenerate() } }
                    self.pending = item
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
                }
            }
            src.setCancelHandler { Darwin.close(fd) }
            src.resume()
            watchers.append(src)
        }
    }

    func flash(_ s: String) {
        withAnimation { toast = s }
        let current = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { [weak self] in
            if self?.toast == current { withAnimation { self?.toast = nil } }
        }
    }

    // MARK: actions

    func action(_ args: [String]) async -> ActionResult {
        if SnapshotCapture.active {return ActionResult(ok:false,message:"Read-only diagnostic capture")}
        let r = await runNode(["local/tools/app-action.mjs"] + args)
        let line = r.out.split(separator: "\n").last.map(String.init) ?? ""
        let res = (try? JSONDecoder().decode(ActionResult.self, from: Data(line.utf8))) ?? ActionResult(ok: false, message: line.isEmpty ? "No response" : line)
        flash(res.message)
        loadFile();loadControl()
        return res
    }

    func approveMail(_ id: String, approve: Bool) async {
        if SnapshotCapture.active {return}
        let r = await runNode(["local/tools/mail-watch/approve.mjs", approve ? "--approve" : "--dismiss", id])
        flash(r.code == 0 ? (approve ? "Tracker updated from email" : "Email suggestion dismissed") : "Tracker refused the change (row changed?)")
        await regenerate()
    }

    /// Evaluate a posting or build a tailored CV through the local dashboard's
    /// audited worker (your Claude plan; no API key). Checks plan usage first.
    func runWorker(job: Job, kind: String, input: String) async {
        if kind == "evaluate" {
            let res = await action(["evaluate-selected", job.id])
            work[job.id] = res.ok ? .done(res.message) : .failed(res.message)
            await regenerate(); return
        }
        guard job.remote.verdict == "eligible", job.expired != true else { work[job.id] = .failed("Confirm fully remote State eligibility and an active posting before preparing materials."); return }
        work[job.id] = .running("Preparing résumé and cover letter drafts…")
        let result = await action(["materials", job.id])
        work[job.id] = result.ok ? .done(result.message) : .failed(result.message)
        await regenerate()
    }

    func open(_ url: String?) { if let url, let u = URL(string: url) {
        guard !ApplySpaceWorkspace.demo else{toast="Demo mode does not open employer websites.";return}
        guard u.scheme=="https" || (u.scheme=="http" && u.host=="127.0.0.1" && u.port==3000) else{toast="Only HTTPS employer links or the local dashboard are allowed.";return};NSWorkspace.shared.open(u)
    } }
    func openFile(_ path: String) { NSWorkspace.shared.open(URL(fileURLWithPath: path.hasPrefix("/") ? path : (careerOpsRoot as NSString).appendingPathComponent(path))) }
    func reveal(_ path: String) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
}

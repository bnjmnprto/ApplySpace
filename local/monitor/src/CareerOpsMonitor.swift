import AppKit
// Native companion. Uses the exact main-app snapshot and action boundary.
import SwiftUI

let careerOpsRoot = Brand.root

@MainActor final class MonitorStore: ObservableObject {
  @Published var emailBusy = false
  @Published var control = SearchControlStatus.idle
  @Published var controlBusy = false
  @Published var data: AppData?
  @Published var message: String?
  private var timer: Timer?
  private let documentEdits = DocumentEditWatcher()
  private var lastControlProbe = Date.distantPast
  private var refreshing = false
  private var lastJSON = Data()
  private var lastControlJSON = Data()
  init() {
    loadSaved()
    invoke("local/tools/app-action.mjs", ["control-status"]) { _ in self.loadSaved() }
    timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in
        self?.loadSaved()
        self?.checkDocumentEdits()
      }
    }
  }
  func invoke(_ script: String, _ args: [String], completion: @escaping (String) -> Void) {
    DispatchQueue.global(qos: .utility).async {
      guard
        let node = [
          Bundle.main.resourceURL?.appendingPathComponent("Runtime/node").path,
          "/usr/local/bin/node", "/opt/homebrew/bin/node",
        ].compactMap({ $0 }).first(where: { FileManager.default.isExecutableFile(atPath: $0) })
      else {
        DispatchQueue.main.async { completion("Node.js unavailable") }
        return
      }
      let p = Process()
      let pipe = Pipe()
      p.executableURL = URL(fileURLWithPath: node)
      p.arguments = [careerOpsRoot + "/" + script] + args
      p.currentDirectoryURL = URL(fileURLWithPath: careerOpsRoot)
      var env = ProcessInfo.processInfo.environment
      env["CAREER_OPS_ROOT"] = careerOpsRoot
      if let runtime = Bundle.main.resourceURL?.appendingPathComponent("Runtime") {
        env["PATH"] = runtime.path + ":" + (env["PATH"] ?? "/usr/bin:/bin")
        env["APPLYSPACE_PYTHON"] = runtime.appendingPathComponent("python/bin/python3").path
      }
      if ApplySpaceWorkspace.portable { env["APPLYSPACE_PORTABLE"] = "1" }
      if ApplySpaceWorkspace.demo {
        env["APPLYSPACE_DEMO"] = "1"
        env["NODE_OPTIONS"] = ApplySpaceWorkspace.demoNodeOptions(root: careerOpsRoot)
      }
      p.environment = env
      p.standardOutput = pipe
      p.standardError = FileHandle.nullDevice
      do {
        try p.run()
        let raw = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        DispatchQueue.main.async { completion(String(data: raw, encoding: .utf8) ?? "") }
      } catch { DispatchQueue.main.async { completion(error.localizedDescription) } }
    }
  }
  private func checkDocumentEdits() {
    if documentEdits.changed(root: careerOpsRoot) {
      invoke("local/tools/app-action.mjs", ["document-sync"]) { _ in self.loadSaved() }
    }
  }
  func loadSaved() {
    if let raw = try? Data(
      contentsOf: URL(fileURLWithPath: careerOpsRoot + "/local/email/status.json")),
      let value = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any],
      let pid = value["pid"] as? Int32
    {
      let current = (value["busy"] as? Bool == true) && Darwin.kill(pid, 0) == 0
      if emailBusy != current { emailBusy = current }
    } else if emailBusy {
      emailBusy = false
    }

    if let raw = try? Data(
      contentsOf: URL(fileURLWithPath: careerOpsRoot + "/local/app/data.json")),
      raw != lastJSON, let d = try? JSONDecoder().decode(AppData.self, from: raw)
    {
      lastJSON = raw
      data = d
    }
    if let raw = try? Data(
      contentsOf: URL(fileURLWithPath: careerOpsRoot + "/local/app/search-status.json")),
      let c = try? JSONDecoder().decode(SearchControlStatus.self, from: raw)
    {
      if raw != lastControlJSON {
        lastControlJSON = raw
        control = c
      }
      if c.needsLivenessCheck, Date().timeIntervalSince(lastControlProbe) > 5 {
        lastControlProbe = Date()
        invoke("local/tools/app-action.mjs", ["control-status"]) { _ in self.loadSaved() }
      }
    }
  }
  func refresh() {
    guard !refreshing else { return }
    refreshing = true
    invoke("local/tools/app-data.mjs", ["--write", "--local-only"]) { _ in
      self.refreshing = false
      self.loadSaved()
    }
  }
  func action(_ cmd: String) {
    controlBusy = true
    invoke("local/tools/app-action.mjs", [cmd]) { output in
      self.message =
        (try? JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])?["message"]
        as? String ?? output
      self.controlBusy = false
      self.loadSaved()
    }
  }
  func openDashboard(review: Bool = false) {
    if review { Theme.shared.set("Application Center", forKey: "navigateTo") }
    let app =
      ApplySpaceWorkspace.portable
      ? Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(
        ApplySpaceWorkspace.demo ? "ApplySpace Demo.app" : "ApplySpace Beta.app")
      : URL(fileURLWithPath: NSHomeDirectory() + "/Applications/ApplySpace.app")
    guard FileManager.default.fileExists(atPath: app.path) else {
      message = "Install the matching ApplySpace app beside its Monitor."
      return
    }
    let config = NSWorkspace.OpenConfiguration()
    if ApplySpaceWorkspace.demo { config.arguments = ["--demo", "--workspace", careerOpsRoot] }
    NSWorkspace.shared.openApplication(at: app, configuration: config)
  }
}

struct MonitorTile: View {
  var title: String
  var value: Int
  var tint: Color
  var compact = false
  var body: some View {
    Group {
      if compact {
        VStack(alignment: .leading, spacing: 3) {
          Text(value.formatted()).font(.system(size: 19, weight: .semibold)).monospacedDigit()
            .foregroundStyle(tint)
          Text(title).font(.system(size: 9)).fixedSize(horizontal: false, vertical: true).frame(
            height: 21, alignment: .topLeading)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(6)
      } else {
        HStack(spacing: 8) {
          Text(value.formatted()).font(.system(size: 22, weight: .semibold)).monospacedDigit()
            .foregroundStyle(tint)
          Text(title).font(.system(size: 10)).fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, minHeight: 30, alignment: .leading).padding(9)
      }
    }.background(Theme.elevated, in: RoundedRectangle(cornerRadius: 10)).overlay(
      RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border, lineWidth: 0.5))
  }
}
struct MonitorView: View {
  @ObservedObject var store: MonitorStore
  @AppStorage("monitorExpanded", store: Theme.shared) private var expanded = true
  @AppStorage("monitorOnTop", store: Theme.shared) private var onTop = true
  @AppStorage("monitorMetricsV1", store: Theme.shared) private var metricSelection = ""
  @AppStorage("monitorReviewPriorities", store: Theme.shared) private var showPriorities = true
  @State private var customize = false
  private var isExpanded: Bool {
    CommandLine.arguments.contains("--compact")
      ? false : CommandLine.arguments.contains("--expanded") ? true : expanded
  }
  private var metrics: [WorkspaceMetric] {
    WorkspaceMetric.decode(metricSelection, defaults: WorkspaceMetric.monitorDefault)
  }
  @AppStorage("appearance", store: Theme.shared) private var appearance = "dark"
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        if ApplySpaceWorkspace.demo {
          Text("DEMO · Synthetic records").font(.caption.bold()).foregroundStyle(Theme.blue)
        }
        if let d = store.data {
          LazyVGrid(
            columns: Array(repeating: GridItem(.flexible()), count: isExpanded ? 2 : 3), spacing: 7
          ) {
            ForEach(metrics) { metric in
              MonitorTile(
                title: metric.title, value: metric.count(d), tint: metric.tint, compact: !isExpanded
              ).help(metric.detail(d)).accessibilityElement(children: .combine)
            }
          }
          if showPriorities {
            let counts = d.reviewPriorityCounts
            VStack(alignment: .leading, spacing: 6) {
              Text("Review priorities").font(.system(size: 9, weight: .medium)).foregroundStyle(
                Theme.muted)
              HStack(spacing: 8) {
                ForEach(PriorityTone.all) { tone in
                  VStack(spacing: 3) {
                    Text("\(counts[tone.level,default:0])").font(
                      .system(size: 14, weight: .semibold)
                    ).foregroundStyle(tone.color)
                    Text(tone.label).font(.system(size: 8)).foregroundStyle(Theme.muted)
                  }.frame(maxWidth: .infinity)
                }
              }
            }.help("Unresolved review opportunities, grouped by the same priority as Overview")
          }

          if let e = d.automation?.evaluation, e.running {
            ProgressView(value: Double(e.done), total: Double(max(1, e.total))) {
              Text("Evaluating \(e.done) of \(e.total)").font(.system(size: 10))
            }
          }
          if isExpanded {
            Divider()
            Text("Recent activity").font(.system(size: 12, weight: .semibold))
            ForEach(d.activity.prefix(3)) { a in
              Text(a.text).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2)
            }
          }
        } else {
          ProgressView("Loading records…")
        }
        if store.emailBusy {
          Button("Stop Email Sync", role: .destructive) {
            store.invoke("local/tools/email-control.mjs", ["stop"]) { _ in }
          }.help("Stops email workers in the main ApplySpace app")
        }
        if let message = store.message {
          Text(message).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(3)
        }
        HStack {
          Button("Search Internships") { store.action("search-internships") }.disabled(
            !store.control.canRun)
          Spacer()
          Button("Review Applications") { store.openDashboard(review: true) }
        }.controlSize(.small)
        HStack {
          Button("Open Full Dashboard") { store.openDashboard() }.buttonStyle(.borderedProminent)
          Spacer()
          Menu {
            Picker("Appearance", selection: $appearance) {
              Text("Dark").tag("dark")
              Text("Light").tag("light")
              Text("Follow macOS").tag("system")
            }
            Button("Quit Monitor") { NSApp.terminate(nil) }
          } label: {
            Image(systemName: "ellipsis.circle")
          }.menuStyle(.borderlessButton).frame(width: 24)
        }.controlSize(.small)
      }
      .padding(.horizontal, 16).padding(.vertical, isExpanded ? 14 : 8)
    }.safeAreaInset(edge: .top, spacing: 0) {
      VStack(spacing: 10) {
        HStack {
          ApplySpaceLogo(size: 26)
          VStack(alignment: .leading, spacing: 2) {
            Text("ApplySpace Monitor").font(.system(size: 15, weight: .semibold))
            Text(
              store.control.mode == "scheduled"
                ? "Scheduled" : store.control.mode == "on-launch" ? "On Launch" : "On Demand"
            ).font(.system(size: 10)).foregroundStyle(.secondary)
          }
          Spacer()
          Button {
            customize.toggle()
          } label: {
            Image(systemName: "slider.horizontal.3")
          }.help("Choose and reorder displayed statistics").popover(isPresented: $customize) {
            VStack {
              MetricChooser(raw: $metricSelection, defaults: WorkspaceMetric.monitorDefault)
              Toggle("Show review priority counters", isOn: $showPriorities).padding(.bottom, 14)
            }
          }
          Button {
            expanded.toggle()
          } label: {
            Image(
              systemName: isExpanded ? "rectangle.compress.vertical" : "rectangle.expand.vertical")
          }.help(isExpanded ? "Compact monitor" : "Expand monitor")
          Button {
            onTop.toggle()
          } label: {
            Image(systemName: onTop ? "pin.fill" : "pin")
          }.help("Always on top")
        }.buttonStyle(.borderless)
        MonitorSearchControls(store: store)
      }.padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 8).background(Theme.background)
    }
    .frame(minWidth: 340, idealWidth: 380, maxWidth: .infinity)
    .background(Theme.background).tint(Theme.blue)
    .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
    .onAppear { Brand.applyAppearance(appearance) }
    .onChange(of: appearance) { Brand.applyAppearance(appearance) }
    .onChange(of: onTop) { AppDelegate.shared?.panel?.level = onTop ? .floating : .normal }
  }
}
final class FloatingPanel: NSPanel {
  init(view: some View) {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 380, height: 560),
      styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
      backing: .buffered, defer: false)
    title = "ApplySpace Monitor"
    titlebarAppearsTransparent = true
    isFloatingPanel = true
    level = Theme.shared.object(forKey: "monitorOnTop") as? Bool == false ? .normal : .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    hidesOnDeactivate = false
    minSize = NSSize(width: 350, height: 330)
    setFrameAutosaveName("CareerOpsMonitorPanel")
    contentView = NSHostingView(rootView: view)
    if !setFrameUsingName("CareerOpsMonitorPanel"), let screen = NSScreen.main {
      setFrameTopLeftPoint(
        NSPoint(x: screen.visibleFrame.maxX - 400, y: screen.visibleFrame.maxY - 40))
    }
  }
}
final class AppDelegate: NSObject, NSApplicationDelegate {
  static var shared: AppDelegate?
  var panel: FloatingPanel?
  static var store: MonitorStore?
  func applicationDidFinishLaunching(_ notification: Notification) {
    Self.shared = self
    DispatchQueue.main.async {
      if let store = Self.store { self.toggle(store) }
      let args = CommandLine.arguments
      if let i = args.firstIndex(of: "--capture-monitor"), args.indices.contains(i + 1) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
          if let panel = self.panel {
            if let i = args.firstIndex(of: "--monitor-height"), args.indices.contains(i + 1),
              let h = Double(args[i + 1])
            {
              panel.setContentSize(NSSize(width: 380, height: h))
            }
            let value: [String: Any] = [
              "windowId": panel.windowNumber, "pid": ProcessInfo.processInfo.processIdentifier,
              "title": panel.title, "root": careerOpsRoot,
            ]
            if let data = try? JSONSerialization.data(withJSONObject: value) {
              try? data.write(to: URL(fileURLWithPath: args[i + 1]), options: .atomic)
            }
          }
        }
      }
    }
  }
  @MainActor func toggle(_ store: MonitorStore) {
    if panel == nil { panel = FloatingPanel(view: MonitorView(store: store)) }
    if panel!.isVisible { panel!.orderOut(nil) } else { panel!.orderFrontRegardless() }
  }
}
@main struct CareerOpsMonitorApp: App {
  @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
  @StateObject var store: MonitorStore
  init() {
    let s = MonitorStore()
    _store = StateObject(wrappedValue: s)
    AppDelegate.store = s
  }
  var body: some Scene {
    MenuBarExtra {
      MonitorView(store: store).frame(width: 380, height: 680)
      if store.emailBusy {
        Button("Stop Email Sync", role: .destructive) {
          store.invoke("local/tools/email-control.mjs", ["stop"]) { _ in }
        }
      }
      Button("Show / Hide Floating Monitor") { delegate.toggle(store) }.padding(12)
    } label: {
      HStack {
        Image(nsImage: Brand.markImage(template: true))
        Text("AS")
      }.accessibilityLabel("ApplySpace Monitor")
    }
    .menuBarExtraStyle(.window)
  }
}

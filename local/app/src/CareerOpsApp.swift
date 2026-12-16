import SwiftUI
import AppKit

@main
struct CareerOpsApp: App {
    @NSApplicationDelegateAdaptor(ApplySpaceWindowDelegate.self) private var windowDelegate
    @State private var showWorkplace=false
    @State private var showProfile=ApplySpaceWorkspace.needsSetup
    @StateObject private var store = Store()
    @StateObject private var email = EmailCoordinator()
    @AppStorage("appearance", store: Theme.shared) private var appearance = "dark"
    @AppStorage("alwaysOnTop") private var alwaysOnTop = false

    var body: some Scene {
        WindowGroup("ApplySpace", id: "main") {
            RootView().foregroundColor(Theme.text).navigationTitle("ApplySpace")
                .environmentObject(store).environmentObject(email)
                .environment(\.openURL,OpenURLAction {url in ApplySpaceWorkspace.demo ? .discarded:.systemAction})
                .onReceive(NotificationCenter.default.publisher(for:Notification.Name("ApplySpaceProfileSettings"))){_ in showProfile=true}
                .sheet(isPresented:$showProfile){ProfileWorkspace()}
                .sheet(isPresented:$showWorkplace){WorkplaceSettingsView()}
                .tint(Theme.blue)
                .frame(minWidth: 980, minHeight: 620)
                .preferredColorScheme(SnapshotCapture.active ? (SnapshotCapture.appearance=="light" ? .light:SnapshotCapture.appearance=="system" ? nil:.dark) : appearance == "light" ? .light : appearance == "dark" ? .dark : nil)
                .onAppear { applyFloat();Brand.applyAppearance(SnapshotCapture.active ? SnapshotCapture.appearance:appearance);SnapshotCapture.start();if !SnapshotCapture.active && !ApplySpaceWorkspace.needsSetup {Task { _ = await runNode(["local/tools/app-action.mjs", "launch"]) }} }
                .onChange(of:email.revision){Task{await store.regenerate()}}
                .onChange(of: alwaysOnTop) { applyFloat() }
                .onChange(of:appearance){Brand.applyAppearance(appearance)}
                .toolbar {SearchWindowToolbar(store:store,appearance:$appearance,alwaysOnTop:$alwaysOnTop)}
        }
        .defaultSize(width: 1440, height: 1000)
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            ApplySpaceCommands()
            CommandGroup(after: .toolbar) {
                Button("Import opportunities…"){NotificationCenter.default.post(name:Notification.Name("ApplySpaceImport"),object:nil)}.keyboardShortcut("i",modifiers:[.command,.shift])
                Button("Search ApplySpace…"){NotificationCenter.default.post(name:.applySpacePalette,object:nil)}.keyboardShortcut("k",modifiers:.command)
                Button("Candidate Profile & Setup…"){showProfile=true}
                Button("Workplace & Location Preferences…"){showWorkplace=true}
                if ApplySpaceWorkspace.demo {Button("Reset synthetic Demo workspace"){Task{_ = await store.action(["demo-reset"]);await store.regenerate()}}}
                Button("Stop Email Sync"){email.stop()}.disabled(!email.busy)
                Button("Stop Search",role:.destructive){Task{await store.searchAction("stop")}}.keyboardShortcut(".",modifiers:.command).disabled(!store.control.canStop)

                Toggle("Keep Window on Top", isOn: $alwaysOnTop).keyboardShortcut("t", modifiers: [.command, .shift])
                Button("Refresh Dashboard") { Task { await store.regenerate() } }.keyboardShortcut("r")
            }
        }
        Window("About ApplySpace",id:"about-applyspace") { ApplySpaceAbout() }.windowResizability(.contentSize)
        Settings { ScrollView { VStack(alignment:.leading,spacing:18) { HStack { ApplySpaceLogo(size:44);ApplySpaceWordmark() };Text(Brand.tagline).foregroundStyle(.secondary);Picker("Appearance",selection:$appearance) { Text("Follow System").tag("system");Text("Dark").tag("dark");Text("Light").tag("light") };DensityPicker();Button("Workplace & Location Preferences…"){showWorkplace=true};Button("Candidate Profile & Matching Weights…"){showProfile=true};RuntimeHealth(processingActive:store.control.active || email.busy);Picker("Operating mode",selection:Binding(get:{store.control.mode},set:{mode in Task{_ = await store.action(["mode",mode])}})){Text("On Demand").tag("on-demand");Text("On Launch").tag("on-launch");Text("Scheduled").tag("scheduled")};Text("On Demand runs only when you choose Run Search. Stop blocks automatic restart until you explicitly run or resume.").font(.caption).foregroundStyle(.secondary);if let data=store.data { ProviderSettings(data:data).environmentObject(store) };Text("On Demand is the default. Provider changes are explicit and never enable paid API billing or bypass included limits.").font(.caption).foregroundStyle(.secondary) }.padding(28) }.frame(width:760,height:740).background(Theme.background).preferredColorScheme(SnapshotCapture.active ? (SnapshotCapture.appearance=="light" ? .light:SnapshotCapture.appearance=="system" ? nil:.dark) : appearance == "light" ? .light : appearance == "dark" ? .dark : nil) }
    }

    private func applyFloat() {
        DispatchQueue.main.async {
            for w in NSApp.windows where w.isVisible && w.canBecomeMain {
                w.level = alwaysOnTop ? .floating : .normal
                w.collectionBehavior = alwaysOnTop ? [.fullScreenAuxiliary, .canJoinAllSpaces] : [.fullScreenPrimary]
            }
        }
    }
}

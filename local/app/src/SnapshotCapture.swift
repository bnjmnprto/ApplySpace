import AppKit
import SwiftUI

/// Explicit local diagnostic export of this application's own rendered views.
/// Reads the live snapshot, performs no job/provider actions and never changes saved filters.
enum SnapshotCapture {
    static let active=ProcessInfo.processInfo.arguments.contains("--capture-ui")
    static var appearance:String {let a=ProcessInfo.processInfo.arguments;if let i=a.firstIndex(of:"--capture-appearance"),a.indices.contains(i+1){return a[i+1]};return "dark"}
    static let configurationNotification=Notification.Name("ApplySpaceDiagnosticConfiguration")
    static let scrollNotification=Notification.Name("ApplySpaceDiagnosticScroll")
    static let pageNotification=Notification.Name("ApplySpaceDiagnosticPage")
    @MainActor private static var started=false
    @MainActor private static var methods:[String:String]=[:]
    @MainActor static func start() {
        guard active,!started else{return};started=true
        let args=ProcessInfo.processInfo.arguments
        if ApplySpaceWorkspace.demo,let i=args.firstIndex(of:"--capture-density"),args.indices.contains(i+1),DisplayDensity(rawValue:args[i+1]) != nil{Theme.shared.set(args[i+1],forKey:"displayDensity")}
        guard let index=args.firstIndex(of:"--capture-ui"),args.indices.contains(index+1) else{return}
        let folder=URL(fileURLWithPath:args[index+1],isDirectory:true)
        do {try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])}catch{NSApp.terminate(nil);return}
        DispatchQueue.main.asyncAfter(deadline:.now()+1.4){
            if let window=NSApp.windows.first(where:{$0.isVisible && $0.canBecomeMain}) {
                let width=args.firstIndex(of:"--capture-width").flatMap{args.indices.contains($0+1) ? Double(args[$0+1]):nil} ?? 1440
                let height=args.firstIndex(of:"--capture-height").flatMap{args.indices.contains($0+1) ? Double(args[$0+1]):nil} ?? 820
                window.setContentSize(NSSize(width:width,height:height));window.toolbar?.sizeMode = .small;window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
            }
            var pages:[(String,Page)]=Page.allCases.map{page in (page == .overview ? "overview":page == .applications ? "application-center":page == .reviewQueue ? "review-queue":page.rawValue.lowercased().replacingOccurrences(of:" ",with:"-"),page)}+[("email-correspondence",.email),("email-account-wizard",.email),("overview-pipeline",.overview),("overview-next-move",.overview),("application-table",.applications),("application-board",.applications),("opportunity-import",.jobs),("global-search",.overview),("application-checklist",.applications),("submitted-applications",.applications),("overview-charts",.overview),("jobs-table",.jobs),("search-options",.overview),("job-filters",.jobs),("candidate-match",.jobs),("workplace-preferences",.jobs),("workplace-filter",.jobs)]
            if args.contains("--capture-match-only"){pages=[("candidate-match",.jobs),("workplace-preferences",.jobs),("workplace-filter",.jobs)]}
            if args.contains("--capture-external"){captureExternal(folder:folder,pages:pages,index:0)}else{capture(folder:folder,pages:pages,index:0)}
        }
    }
    @MainActor private static func captureExternal(folder:URL,pages:[(String,Page)],index:Int) {
        guard index<pages.count else {finishExternal(folder:folder,pages:pages);return}
        let page=pages[index];NotificationCenter.default.post(name:pageNotification,object:page.1.rawValue)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.2){NotificationCenter.default.post(name:configurationNotification,object:["import":page.0=="opportunity-import" ? "open":"closed","palette":page.0=="global-search" ? "open":"closed","candidateMatch":page.0=="candidate-match" ? "open":"closed","workplacePreferences":page.0=="workplace-preferences" ? "open":"closed","workplaceFilter":page.0=="workplace-filter" ? "remote,hybrid":"","emailSection":page.0=="email-correspondence" ? "All correspondence":"Accounts","emailWizard":page.0=="email-account-wizard" ? "open":"closed","priority":"All","mode":page.0=="jobs-table" ? "Table":"Cards","searchOptions":page.0=="search-options" ? "open":"closed","filters":page.0=="job-filters" ? "open":"closed","centerMode":page.0=="application-board" ? "Board":page.0=="application-table" ? "Table":"Default","lifecycle":page.0=="submitted-applications" ? "Submitted":"All","detailTarget":page.0=="application-checklist" ? "checklist":""])}
        if page.1 == .overview {DispatchQueue.main.asyncAfter(deadline:.now()+0.35){NotificationCenter.default.post(name:scrollNotification,object:page.0=="overview-charts" ? "dashboard-charts":page.0=="overview-pipeline" ? "application-pipeline":page.0=="overview-next-move" ? "next-move":"dashboard-top")}}
        DispatchQueue.main.asyncAfter(deadline:.now()+0.8){
            guard let window=NSApp.windows.first(where:{$0.isVisible && $0.canBecomeMain}) else{return}
            window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);window.contentView?.layoutSubtreeIfNeeded();window.displayIfNeeded()
            var request:[String:Any]=["sequence":index,"page":page.0,"pageTitle":page.1.rawValue,"windowId":window.windowNumber,"pid":ProcessInfo.processInfo.processIdentifier,"nativeToolbar":window.toolbar != nil,"toolbarChromePoints":window.frame.height-window.contentLayoutRect.height,"windowWidth":window.frame.width,"windowHeight":window.frame.height,"contentLayoutWidth":window.contentLayoutRect.width,"contentLayoutHeight":window.contentLayoutRect.height]
            if let popup=NSApp.windows.first(where:{$0.isVisible && String(describing:type(of:$0)).contains("Popover")}){request["popoverWindowId"]=popup.windowNumber}
            if let data=try? JSONSerialization.data(withJSONObject:request,options:.prettyPrinted){try? data.write(to:folder.appendingPathComponent("capture-request.json"),options:.atomic)}
            waitForExternal(folder:folder,pages:pages,index:index,attempt:0)
        }
    }
    @MainActor private static func waitForExternal(folder:URL,pages:[(String,Page)],index:Int,attempt:Int) {
        guard attempt<600 else{NSApp.terminate(nil);return}
        if let data=try? Data(contentsOf:folder.appendingPathComponent("capture-ack.json")),let value=(try? JSONSerialization.jsonObject(with:data)) as? [String:Any],value["sequence"] as? Int == index {
            captureExternal(folder:folder,pages:pages,index:index+1);return
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.05){waitForExternal(folder:folder,pages:pages,index:index,attempt:attempt+1)}
    }
    @MainActor private static func finishExternal(folder:URL,pages:[(String,Page)]) {
        let manifest:[String:Any]=["product":"ApplySpace","method":"Host capture of the observed own installed window ID","dataMutations":false,"pages":pages.map{$0.0},"bundle":Bundle.main.bundleURL.path]
        if let data=try? JSONSerialization.data(withJSONObject:manifest,options:.prettyPrinted){try? data.write(to:folder.appendingPathComponent("capture-manifest.json"))};NSApp.terminate(nil)
    }
    @MainActor private static func capture(folder:URL,pages:[(String,Page)],index:Int) {
        guard index<pages.count else {
            let manifest:[String:Any]=["product":"ApplySpace","source":"Actual installed native views with the current local data snapshot","executable":Bundle.main.bundleURL.path,"dataMutations":false,"captureDate":ISO8601DateFormatter().string(from:Date()),"pages":pages.map{$0.0},"captureMethods":methods]
            if let data=try? JSONSerialization.data(withJSONObject:manifest,options:.prettyPrinted){try? data.write(to:folder.appendingPathComponent("capture-manifest.json"))}
            NSApp.terminate(nil);return
        }
        NotificationCenter.default.post(name:pageNotification,object:pages[index].1.rawValue)
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25){NotificationCenter.default.post(name:configurationNotification,object:["priority":pages[index].0=="review-queue-medium" ? "medium":"All","mode":pages[index].0=="jobs-table" ? "Table":"Cards"])}
        if pages[index].0=="dashboard" {DispatchQueue.main.asyncAfter(deadline:.now()+0.5){NotificationCenter.default.post(name:scrollNotification,object:"dashboard-top")}}
        if pages[index].0=="dashboard-charts" {NotificationCenter.default.post(name:scrollNotification,object:nil)}
        DispatchQueue.main.asyncAfter(deadline:.now()+1.3){
            if let window=NSApp.windows.first(where:{$0.isVisible && $0.canBecomeMain}),let view=window.contentView {
                window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);window.displayIfNeeded();view.layoutSubtreeIfNeeded()
                let url=folder.appendingPathComponent(pages[index].0+".png")
                let process=Process();process.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture");process.arguments=["-x","-o","-l",String(window.windowNumber),url.path];process.standardError=FileHandle.nullDevice
                do {try process.run();process.waitUntilExit()}catch{}
                if process.terminationStatus==0,let image=NSImage(contentsOf:url),let cg=image.cgImage(forProposedRect:nil,context:nil,hints:nil) {
                    methods[pages[index].0]="Own installed application window; WindowServer screenshot"
                    if index==0,let sidebar=cg.cropping(to:CGRect(x:0,y:0,width:min(456,cg.width),height:cg.height)){let rep=NSBitmapImageRep(cgImage:sidebar);try? rep.representation(using:.png,properties:[:])?.write(to:folder.appendingPathComponent("sidebar.png"))}
                }else{methods[pages[index].0]="Native view cache fallback";save(view,rect:view.bounds,to:url);if index==0{save(view,rect:NSRect(x:0,y:0,width:min(255,view.bounds.width),height:view.bounds.height),to:folder.appendingPathComponent("sidebar.png"))}}

            }
            for name in [pages[index].0+".png","sidebar.png"] {try? FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:folder.appendingPathComponent(name).path)}
            capture(folder:folder,pages:pages,index:index+1)
        }
    }
    @MainActor private static func save(_ view:NSView,rect:NSRect,to url:URL) {
        guard let rep=view.bitmapImageRepForCachingDisplay(in:rect) else{return}
        view.cacheDisplay(in:rect,to:rep)
        if let png=rep.representation(using:.png,properties:[:]){try? png.write(to:url);try? FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)}
    }
}

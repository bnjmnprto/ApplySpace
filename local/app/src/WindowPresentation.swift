import AppKit
import SwiftUI

/// Present the primary native window when macOS restores an app without a visible scene.
@MainActor final class ApplySpaceWindowDelegate:NSObject,NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification:Notification){DispatchQueue.main.asyncAfter(deadline:.now()+0.4){self.presentMainWindow()}}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows:Bool)->Bool {if !hasVisibleWindows{presentMainWindow()};return true}
    private func presentMainWindow(){
        if SnapshotCapture.active {SnapshotCapture.recordWindowPresentation()}
        if let window=NSApp.windows.first(where:{$0.canBecomeMain && $0.title != "About ApplySpace" && $0.title != "Settings"}){window.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true);return}
        for parent in NSApp.mainMenu?.items ?? [] {guard let menu=parent.submenu else{continue};if let index=menu.items.firstIndex(where:{["New Window","New ApplySpace Window"].contains($0.title)}) {menu.performActionForItem(at:index);return}}
    }
}
extension SnapshotCapture {
    @MainActor static func recordWindowPresentation(){
        let args=ProcessInfo.processInfo.arguments;guard let i=args.firstIndex(of:"--capture-ui"),args.indices.contains(i+1) else{return}
        let value:[String:Any]=["windows":NSApp.windows.map{["title":$0.title,"visible":$0.isVisible,"main":$0.canBecomeMain]},"menus":(NSApp.mainMenu?.items ?? []).map{["title":$0.title,"items":$0.submenu?.items.map{$0.title} ?? []]}]
        if let data=try? JSONSerialization.data(withJSONObject:value,options:.prettyPrinted){try? data.write(to:URL(fileURLWithPath:args[i+1]+"/presentation.json"))}
    }
}

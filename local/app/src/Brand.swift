import SwiftUI
import AppKit

enum Brand {
    static let name="ApplySpace"
    static let monitor="ApplySpace Monitor"
    static let tagline="Your entire job search. One space."
    static let bundle="com.benjaminprieto.applyspace"
    static let monitorBundle="com.benjaminprieto.applyspace.monitor"
    static let root=ApplySpaceWorkspace.root
    static let shared: UserDefaults = {
        if ApplySpaceWorkspace.demo || ApplySpaceWorkspace.portable {return ApplySpaceWorkspace.shared}
        for (old,new) in [("com.benjaminprieto.vocantum",bundle),("com.benjaminprieto.vocantum.monitor",monitorBundle),("com.benjaminprieto.vocantum.shared","com.benjaminprieto.applyspace.shared"),("local.careerops.app",bundle),("local.careerops.monitor",monitorBundle),("local.careerops.shared","com.benjaminprieto.applyspace.shared")] {
            if UserDefaults.standard.persistentDomain(forName:new)==nil, let values=UserDefaults.standard.persistentDomain(forName:old) { UserDefaults.standard.setPersistentDomain(values,forName:new) }
        }
        return UserDefaults(suiteName:"com.benjaminprieto.applyspace.shared")!
    }()
    static func applyAppearance(_ mode:String) {NSApp.appearance=mode=="dark" ? NSAppearance(named:.darkAqua):mode=="light" ? NSAppearance(named:.aqua):nil}
    static func markImage(template: Bool=false) -> NSImage {
        let image=NSImage(size:NSSize(width:32,height:32),flipped:false) { rect in
            let scale=rect.width/128
            let paths:[([(CGFloat,CGFloat)],NSColor)]=[
                ([(12,25),(40,53),(69,25)],NSColor(srgbRed:0.30,green:0.47,blue:0.89,alpha:1)),
                ([(31,25),(61,71),(106,25)],NSColor(srgbRed:0.36,green:0.56,blue:0.96,alpha:1)),
                ([(52,25),(100,89),(116,73),(116,25)],NSColor(srgbRed:0.55,green:0.80,blue:1,alpha:1)),
                ([(12,25),(116,25)],NSColor(srgbRed:0.40,green:0.65,blue:1,alpha:1))]
            for (points,color) in paths {let p=NSBezierPath();p.lineWidth=4.5*scale;p.lineJoinStyle = .miter;p.lineCapStyle = .butt;for (i,v) in points.enumerated(){let pt=NSPoint(x:v.0*scale,y:v.1*scale);if i==0 {p.move(to:pt)} else {p.line(to:pt)}};(template ? NSColor.black:color).setStroke();p.stroke()};return true
        }
        image.isTemplate=template;return image
    }
}
struct ApplySpaceLogo: View {
    var size: CGFloat=30
    var body: some View {Image(nsImage:Brand.markImage()).resizable().interpolation(.high).frame(width:size,height:size).accessibilityLabel("ApplySpace geometric pathway logo")}
}
struct ApplySpaceWordmark: View {
    var body: some View { VStack(alignment:.leading,spacing:4) {Text("ApplySpace").font(.system(size:22,weight:.semibold)).tracking(-0.7);Text("JOB SEARCH & APPLICATION INTELLIGENCE").font(.system(size:6.5,weight:.semibold)).tracking(0.5).foregroundStyle(Theme.blue.opacity(0.85))} }
}
struct ApplySpaceAbout: View {
    @AppStorage("appearance",store:Theme.shared) private var appearance="dark"
    var body: some View {VStack(alignment:.leading,spacing:18) {
        HStack(spacing:18){ApplySpaceLogo(size:70);VStack(alignment:.leading,spacing:6){Text("ApplySpace").font(.system(size:34,weight:.semibold)).tracking(-1);Text("Job Search & Application Intelligence").foregroundStyle(.secondary)}}
        Text(Brand.tagline).font(.custom("AvenirNext-Italic",size:16))
        Text("Developed by Benjamin Prieto. ApplySpace-specific enhancements include the native macOS interface, opportunity and career intelligence, document auditing, private workflow and geometric identity.").font(.system(size:13))
        Divider()
        Text("Built on the open-source Career-Ops foundation. Original copyright © 2026 Santiago Fernández de Valderrama, licensed under MIT. ApplySpace is an independent product and is not endorsed by or affiliated with the upstream developer.").font(.system(size:12)).foregroundStyle(.secondary)
        HStack{Button("License & third-party notices"){NSWorkspace.shared.open(URL(fileURLWithPath:Brand.root+"/docs/applyspace/THIRD_PARTY_NOTICES.md"))};Button("Product guide"){NSWorkspace.shared.open(URL(fileURLWithPath:Brand.root+"/docs/applyspace/PRODUCT.md"))}}
    }.padding(30).frame(width:600).background(Theme.background).preferredColorScheme(appearance == "light" ? .light : appearance == "dark" ? .dark : nil)}
}
struct ApplySpaceCommands: Commands {
    @Environment(\.openWindow) var openWindow
    var body: some Commands {CommandGroup(replacing:.appInfo) {Button("About ApplySpace"){openWindow(id:"about-applyspace")}};CommandGroup(replacing:.help) {Button("ApplySpace Product Guide"){NSWorkspace.shared.open(URL(fileURLWithPath:Brand.root+"/docs/applyspace/PRODUCT.md"))};Button("Recovery & Migration Guide"){NSWorkspace.shared.open(URL(fileURLWithPath:Brand.root+"/docs/applyspace/MIGRATION.md"))}}}
}

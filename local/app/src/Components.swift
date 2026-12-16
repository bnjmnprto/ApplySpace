import SwiftUI
import AppKit

struct Card<Content: View>: View {
    var padding: CGFloat = 20
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius:18,style:.continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.border.opacity(0.65)))
    }
}

struct SummaryCard: View {
    var title: String
    var value: Int
    var symbol: String
    var tint: Color
    var caption: String? = nil
    var action: (() -> Void)? = nil
    @State private var hover = false
    var body: some View {
        Button { action?() } label: {
            Card(padding: 16) {
                VStack(alignment:.leading,spacing:12) {
                    HStack {Text(title.uppercased()).font(.system(size:9,weight:.semibold)).tracking(0.8).foregroundStyle(.secondary);Spacer();Image(systemName:symbol).font(.system(size:15,weight:.medium)).foregroundStyle(tint.opacity(0.85))}
                    HStack(alignment:.firstTextBaseline){Text(value.formatted()).font(.system(size:32,weight:.semibold)).tracking(-1.3).monospacedDigit();Spacer();if action != nil{Image(systemName:"arrow.up.right").font(.system(size:10,weight:.medium)).foregroundStyle(Theme.muted)}}
                    if let caption{Text(caption).font(.system(size:10)).foregroundStyle(.secondary).lineLimit(2)}
                }.frame(maxWidth:.infinity,minHeight:67,alignment:.leading)
            }
            .opacity(hover ? 0.9 : 1)
            .animation(.easeOut(duration: 0.15), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct Pill: View {
    var text: String
    var color: Color
    var symbol: String? = nil
    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(size: 9, weight: .bold)) }
            else { Circle().fill(color).frame(width: 6, height: 6) }
            Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .foregroundStyle(color)
        .background(Capsule().fill(color.opacity(0.13)))
    }
}

struct StatusPill: View {
    var status: String
    var body: some View { Pill(text: status, color: Palette.status(status)) }
}

struct RemoteBadge: View {
    var remote: RemoteInfo
    var body: some View {
        let unknown=remote.verdict=="unknown" || remote.text.hasPrefix("No role-specific") || remote.text.hasPrefix("No remote wording")
        Pill(text: unknown ? "Remote unknown":Palette.remoteLabel(remote.verdict), color: unknown ? Theme.muted:Palette.remote(remote.verdict),
             symbol: remote.verdict == "eligible" ? "checkmark" : remote.verdict == "restricted" ? "exclamationmark" : remote.verdict == "not-remote" ? "xmark" : "house")
            .help(remote.text)
    }
}

struct ScoreView: View {
    var score: Double?
    var compact = true
    var body: some View {
        if let score {
            HStack(spacing: 6) {
                Text(String(format: "%.1f", score))
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Palette.score(score))
                if !compact {
                    Text("/ 5").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(Palette.score(score)).frame(width: g.size.width * min(1, score / 5))
                    }
                }
                .frame(width: compact ? 36 : 80, height: 5)
            }
        } else {
            Text("Not evaluated").font(.system(size: 11)).foregroundStyle(Theme.muted)
        }
    }
}

/// Company logo through the local dashboard's on-disk logo cache; a colored monogram when none.
struct LogoView: View {
    @EnvironmentObject private var store:Store
    var company: String
    var size: CGFloat = 22
    var body: some View {
        let path=store.data?.jobs.first(where:{$0.company==company})?.logoPath
        Group {if let path,let image=NSImage(contentsOfFile:path){Image(nsImage:image).resizable().interpolation(.high).scaledToFit().padding(size*0.08).background(.white)}else{monogram}}
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
    private var monogram: some View {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            .fill(Palette.monogram(company).gradient)
            .overlay(Text(String(company.prefix(1)).uppercased()).font(.system(size: size * 0.5, weight: .bold, design: .rounded)).foregroundStyle(.white))
    }
}

struct SectionHeader: View {
    var title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 14, weight: .semibold))
            if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary) }
        }
    }
}

struct Toast: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
    }
}

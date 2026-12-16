import SwiftUI

/// No independent process state: all actions cross the same guarded main-app boundary.
struct MonitorSearchControls: View {
  @ObservedObject var store: MonitorStore
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 7) {
        Circle().fill(
          store.control.status == "Paused"
            ? Theme.warning
            : store.control.status == "Stopping" || store.control.status == "Error"
              ? Theme.danger : Theme.blue
        ).frame(width: 6, height: 6)
        Text(store.control.status).font(.system(size: 11, weight: .semibold))
        Spacer()
        Button {
          store.refresh()
        } label: {
          Image(systemName: "arrow.clockwise")
        }.help("Refresh Dashboard · local records only").accessibilityLabel("Refresh Dashboard")
      }.buttonStyle(.borderless)
      HStack(spacing: 6) {
        control("Run Search", "play.fill", "search", store.control.canRun, Theme.blue)
        control("Stop Search", "stop.fill", "stop", store.control.canStop, Theme.danger)
        Menu {
          Button("Pause Search") { store.action("pause") }.disabled(!store.control.canPause)
          Button("Resume Search") { store.action("resume") }.disabled(!store.control.canResume)
          Button("Refresh Dashboard") { store.refresh() }
          Divider()
          Text(store.control.detail ?? "On Demand · one cycle per Run")
          Button("Open Automation") {
            Theme.shared.set("Automation", forKey: "navigateTo")
            store.openDashboard()
          }
        } label: {
          Image(systemName: "ellipsis")
        }.menuStyle(.borderlessButton).frame(width: 22).help(
          "Pause, Resume, Refresh and processing details")
      }
    }.padding(10).background(Theme.sidebar, in: RoundedRectangle(cornerRadius: 10)).overlay(
      RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border))
  }
  private func control(
    _ title: String, _ symbol: String, _ cmd: String, _ enabled: Bool, _ tint: Color
  ) -> some View {
    Button {
      store.action(cmd)
    } label: {
      Label(title, systemImage: symbol).font(.system(size: 11, weight: .semibold)).frame(
        maxWidth: .infinity
      ).padding(.vertical, 7).foregroundStyle(enabled ? tint : Theme.muted.opacity(0.5)).background(
        tint.opacity(enabled ? 0.14 : 0.025), in: RoundedRectangle(cornerRadius: 7)
      ).overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(tint.opacity(enabled ? 0.4 : 0.1)))
    }.buttonStyle(.plain).disabled(!enabled || (store.controlBusy && cmd != "stop")).help(
      cmd == "stop"
        ? "Stop all owned search workers and preserve checkpoints"
        : "Run one complete discovery and evaluation cycle")
  }
}

import AppKit
import EventKit
import SwiftUI

@MainActor final class NativeCalendarWriter: ObservableObject {
  @Published var message = ""
  @Published var busy = false
  private let eventStore = EKEventStore()
  func add(_ item: WorkspaceEvent) async {
    guard !ApplySpaceWorkspace.demo else {
      message = "Demo cannot access external calendars."
      return
    }
    busy = true
    defer { busy = false }
    do {
      let granted = try await eventStore.requestWriteOnlyAccessToEvents()
      guard granted else {
        message = "Calendar access was declined. Your local calendar is unchanged."
        return
      }
      guard let date = Fmt.date(item.start), let calendar = eventStore.defaultCalendarForNewEvents
      else {
        message = "No writable default calendar or valid event date is available."
        return
      }
      let key = "calendarExport:" + item.id
      if Theme.shared.string(forKey: key) != nil {
        message = "This event was already added. Manage any later edits in Calendar."
        return
      }
      let event = EKEvent(eventStore: eventStore)
      event.title = item.title
      event.notes = item.notes
      event.calendar = calendar
      event.startDate = date
      event.isAllDay = item.allDay
      event.endDate =
        item.end.flatMap { Fmt.date($0) } ?? date.addingTimeInterval(item.allDay ? 86400 : 3600)
      if event.endDate <= date {
        event.endDate = date.addingTimeInterval(item.allDay ? 86400 : 3600)
      }
      try eventStore.save(event, span: .thisEvent, commit: true)
      Theme.shared.set(event.eventIdentifier ?? item.id, forKey: key)
      message = "Event added to your default calendar. No existing events were read."
    } catch { message = error.localizedDescription }
  }
}
struct UnifiedCalendarView: View {
  @EnvironmentObject var store: Store
  var data: AppData
  @StateObject private var premium = PremiumStore()
  @StateObject private var writer = NativeCalendarWriter()
  @State private var month = Date()
  @State private var type = "All"
  @State private var newEvent = false
  @State private var external: WorkspaceEvent?
  private var events: [WorkspaceEvent] {
    (premium.data?.events ?? []).filter {
      (type == "All" || $0.kind == type)
        && $0.start.hasPrefix(centerDateKey(month, format: "yyyy-MM"))
    }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 17) {
        HStack {
          Text("Application calendar").font(.largeTitle.bold())
          Spacer()
          Button("Add event") { newEvent = true }
          Button("Export calendar…") { exportICS() }
        }
        Text(
          "Interviews, assessments, employer deadlines, follow-ups and internship start dates. Unknown dates are omitted. Existing Internship Calendar remains available below."
        ).font(.system(size: 12)).foregroundStyle(Theme.muted)
        HStack {
          Button("‹") {
            month = Calendar.current.date(byAdding: .month, value: -1, to: month) ?? month
          }
          Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
          Button("›") {
            month = Calendar.current.date(byAdding: .month, value: 1, to: month) ?? month
          }
          Spacer()
          Picker("Type", selection: $type) {
            ForEach(
              ["All", "Interview", "Assessment", "Deadline", "Follow-up", "Internship start"],
              id: \.self
            ) { Text($0) }
          }.frame(width: 220)
        }
        if !premium.error.isEmpty { Text(premium.error).font(.caption) }
        if !writer.message.isEmpty {
          Text(writer.message).font(.caption).foregroundStyle(Theme.blue)
        }
        if premium.data == nil {
          ProgressView("Loading saved events…")
        } else if events.isEmpty {
          ContentUnavailableView(
            "No dated events this month", systemImage: "calendar",
            description: Text("Only captured or personally confirmed dates are shown."))
        }
        ForEach(events) { e in
          PremiumPanel {
            HStack(alignment: .top) {
              VStack(alignment: .leading, spacing: 8) {
                Text(e.start).font(.caption).foregroundStyle(Theme.blue)
                Text(e.title).font(.headline)
                Text(e.kind + " · " + e.source).font(.caption).foregroundStyle(Theme.muted)
                Text(e.notes).font(.system(size: 11)).textSelection(.enabled)
              }
              Spacer()
              Button("Add to macOS Calendar…") { external = e }.disabled(
                ApplySpaceWorkspace.demo || writer.busy)
            }
          }
        }
        Text(
          "External calendar access is requested only after you confirm a specific event. Write-only access adds to your default writable macOS calendar, including a supported account already configured in Calendar. Direct Google/Microsoft OAuth sync is not enabled."
        ).font(.caption).foregroundStyle(Theme.muted)
        DisclosureGroup("Internship deadlines and missing-date clarification") {
          InternshipCalendarView(data: data).frame(height: 500)
        }
      }.padding(26)
    }.task { await premium.load() }.sheet(isPresented: $newEvent) {
      CalendarEventEditor(data: data, premium: premium)
    }.confirmationDialog(
      "Add this exact event to your default macOS calendar?",
      isPresented: Binding(get: { external != nil }, set: { if !$0 { external = nil } })
    ) {
      Button("Authorize and add event") {
        if let e = external {
          Task { await writer.add(e) }
          external = nil
        }
      }
    } message: {
      Text(
        (external?.title ?? "") + "\n" + (external?.start ?? "")
          + "\nNo existing calendar events will be read.")
    }
  }
  private func exportICS() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "ApplySpace-calendar.ics"
    guard panel.runModal() == .OK, let file = panel.url else { return }
    let escape: (String) -> String = {
      $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\n", with: "\\n")
        .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: ";", with: "\\;")
    }
    var lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//ApplySpace//Calendar//EN"]
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    let stamp = formatter.string(from: Date()).replacingOccurrences(of: "-", with: "")
      .replacingOccurrences(of: ":", with: "")
    for e in premium.data?.events ?? [] {
      guard let date = Fmt.date(e.start) else { continue }
      let start =
        e.allDay
        ? centerDateKey(date, format: "yyyyMMdd")
        : formatter.string(from: date).replacingOccurrences(of: "-", with: "").replacingOccurrences(
          of: ":", with: "")
      lines += [
        "BEGIN:VEVENT", "UID:" + e.id + "@applyspace.local", "DTSTAMP:" + stamp,
        (e.allDay ? "DTSTART;VALUE=DATE:" : "DTSTART:") + start, "SUMMARY:" + escape(e.title),
        "DESCRIPTION:" + escape(e.notes), "END:VEVENT",
      ]
    }
    lines += ["END:VCALENDAR", ""]
    do {
      try lines.joined(separator: "\r\n").write(to: file, atomically: true, encoding: .utf8)
    } catch { store.flash(error.localizedDescription) }
  }
}
struct CalendarEventEditor: View {
  @Environment(\.dismiss) var dismiss
  var data: AppData
  @ObservedObject var premium: PremiumStore
  @State private var job = ""
  @State private var kind = "Interview"
  @State private var title = ""
  @State private var notes = ""
  @State private var date = Date()
  @State private var end = Date().addingTimeInterval(3600)
  @State private var allDay = false
  @State private var confirmed = false
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Confirm a calendar event").font(.title2.bold())
      Picker("Opportunity", selection: $job) {
        Text("Choose…").tag("")
        ForEach(data.jobs) { j in Text(j.company + " · " + j.title).tag(j.id) }
      }
      Picker("Type", selection: $kind) {
        ForEach(
          ["Interview", "Assessment", "Deadline", "Follow-up", "Internship start"], id: \.self
        ) { Text($0) }
      }
      TextField("Event title", text: $title)
      DatePicker("Start", selection: $date)
      DatePicker("End", selection: $end)
      Toggle("All-day", isOn: $allDay)
      TextField("Notes and timezone details", text: $notes, axis: .vertical)
      Toggle("I verified this event's date, time and opportunity", isOn: $confirmed)
      Text(premium.error).font(.caption)
      HStack {
        Button("Cancel") { dismiss() }
        Button("Save local event") {
          let f = ISO8601DateFormatter()
          Task {
            if await premium.save(
              "calendar-save",
              [
                "jobId": job, "kind": kind, "title": title,
                "start": allDay ? centerDateKey(date) : f.string(from: date),
                "end": f.string(from: end), "allDay": allDay, "notes": notes,
                "confirmed": confirmed,
              ])
            {
              dismiss()
            }
          }
        }.disabled(job.isEmpty || title.isEmpty || !confirmed || end < date)
      }
    }.textFieldStyle(.roundedBorder).padding(24).frame(width: 650)
  }
}

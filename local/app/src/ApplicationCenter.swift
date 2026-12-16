import AppKit
import SwiftUI

func centerDateKey(_ date: Date, format: String = "yyyy-MM-dd") -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.calendar = Calendar(identifier: .gregorian)
  f.timeZone = TimeZone(identifier: "America/New_York")
  f.dateFormat = format
  return f.string(from: date)
}

func centerJSON(_ object: [String: Any]) -> String {
  String(data: (try? JSONSerialization.data(withJSONObject: object)) ?? Data(), encoding: .utf8)
    ?? "{}"
}

struct ApplicationCenterView: View {
  @EnvironmentObject var store: Store
  var data: AppData
  var initialPopulation: String? = nil
  var initialPriority = "All"
  var queueOnly = false
  var interviewOnly = false
  @State private var selected: String?
  @State private var search = ""
  @AppStorage("workplaceFilters", store: Theme.shared) private var workplaceFilters = ""
  @AppStorage("matchMetric", store: Theme.shared) private var matchMetric = "Overall"
  @AppStorage("matchMinimum", store: Theme.shared) private var matchMinimum = 0.0
  @AppStorage("matchCompleteness", store: Theme.shared) private var matchCompleteness = "All"
  @AppStorage("matchEligibility", store: Theme.shared) private var matchEligibility = "All"

  @State private var status = "All"
  @State private var showDeferred = false
  @State private var priorityLevel = "All"
  @State private var focus = "All tasks"
  @State private var sorting = "Priority"
  @State private var compactDetail = false
  @State private var lifecycle = "All"
  @State private var taskType = "All tasks"
  @AppStorage("applicationCenterViewV1", store: Theme.shared) private var savedView = "Cards"
  @State private var viewMode = "Cards"
  private var visible: [ReadinessEntry] {
    entries.filter { e in
      let p = data.jobs.first { $0.id == e.jobId }?.actionPriority
      return matchesPriority(p, level: priorityLevel, focus: focus)
    }.sorted { a, b in
      let ja = data.jobs.first { $0.id == a.jobId }
      let jb = data.jobs.first { $0.id == b.jobId }
      switch sorting {
      case "Employer": return (ja?.company ?? "") < (jb?.company ?? "")
      case "Deadline": return (a.deadline ?? "9999") < (b.deadline ?? "9999")
      case "Geographic eligibility": return (ja?.sortGeography ?? 2) < (jb?.sortGeography ?? 2)
      case "Evidence completeness":
        return (ja?.sortEvidenceCoverage ?? -1) > (jb?.sortEvidenceCoverage ?? -1)
      case "Evidence match": return (ja?.sortMatch ?? -1) > (jb?.sortMatch ?? -1)
      case "Technical match": return (ja?.sortTechnical ?? -1) > (jb?.sortTechnical ?? -1)
      case "Education match": return (ja?.sortEducation ?? -1) > (jb?.sortEducation ?? -1)
      case "Experience match": return (ja?.sortExperience ?? -1) > (jb?.sortExperience ?? -1)
      case "Qualification": return (ja?.score ?? -1) > (jb?.score ?? -1)
      default:
        return (ja?.sortPriority ?? 2) == (jb?.sortPriority ?? 2)
          ? a.priority > b.priority : (ja?.sortPriority ?? 2) > (jb?.sortPriority ?? 2)
      }
    }
  }

  private var entries: [ReadinessEntry] {
    (data.center?.entries ?? []).filter { e in
      guard let j = data.jobs.first(where: { $0.id == e.jobId }) else { return false }
      return matchesWorkplace(j, workplaceFilters)
        && matchesCandidate(
          j, metric: matchMetric, minimum: matchMinimum, completeness: matchCompleteness,
          eligibility: matchEligibility)
        && (initialPopulation == nil || data.contains(initialPopulation!, j))
        && (!queueOnly
          || (j.workflow?.active == true && (!e.submitted || e.followupReminderDue == true)
            && !(j.workflow?.tasks.isEmpty ?? true)
            && (showDeferred || (!e.skipped && e.deferredUntil == nil))))
        && (queueOnly || lifecycle == "All" || j.workflow?.stage == lifecycle)
        && (taskType == "All tasks"
          || j.workflow?.tasks.contains(where: { $0.id == taskType }) == true)
        && (status == "All" || e.labels.contains(status))
        && (search.isEmpty || "\(j.company) \(j.title)".localizedCaseInsensitiveContains(search))
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 17) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 7) {
          Text(
            interviewOnly ? "Interview Center" : queueOnly ? "Review Queue" : "Application Center"
          ).font(.system(size: 30, weight: .semibold)).tracking(-0.8)
          Text(
            queueOnly
              ? "Resolve outstanding tasks · grouped by opportunity · eligibility and approvals remain mandatory."
              : "Manage application stages, approved materials, history and follow-ups."
          ).font(.system(size: 12)).foregroundStyle(.secondary)
        }
        Spacer()
        if queueOnly {
          Toggle("Deferred / skipped", isOn: $showDeferred).toggleStyle(.checkbox).font(
            .system(size: 10))
        }
      }
      if viewMode != "Board" {
        if !queueOnly {
          WrappingControls(spacing: 6) {
            Button("All · \(data.count("all"))") { lifecycle = "All" }.buttonStyle(.bordered)
            ForEach(data.workflowIntelligence?.stages ?? []) { stage in
              Button("\(stage.label) · \(stage.count)") { lifecycle = stage.label }.buttonStyle(
                .bordered
              ).tint(lifecycle == stage.label ? Theme.blue : Theme.muted).help(stage.definition)
            }
          }
        }
        if queueOnly {
          WrappingControls(spacing: 7) {
            ForEach(
              [
                "remote", "academic", "resume", "cover", "screening", "qualifications",
                "supporting", "final", "deadline", "followup",
              ], id: \.self
            ) { kind in
              let count = entries.filter { e in
                data.jobs.first { $0.id == e.jobId }?.workflow?.tasks.contains { $0.id == kind }
                  == true
              }.count
              Button("\(taskLabel(kind)) · \(count)") {
                taskType = taskType == kind ? "All tasks" : kind
              }.font(.system(size: 10)).tint(taskType == kind ? Theme.blue : Theme.muted)
            }
          }
        }
        PriorityControls(
          priorities: entries.compactMap { e in data.jobs.first { $0.id == e.jobId }?.actionPriority
          }, level: $priorityLevel, focus: $focus)
        WrappingControls(spacing: 12) {
          TextField("Search employer or role", text: $search).textFieldStyle(.roundedBorder).frame(
            width: 230)
          Picker("Readiness", selection: $status) {
            ForEach(
              [
                "All", "Ready", "Documents approval", "Screening answers required",
                "Qualifications review", "Supporting documents review", "Final application review",
                "Remote confirmation", "Graduation confirmation", "Evaluation pending",
                "Deadline approaching", "Follow-up due", "Submitted",
              ], id: \.self
            ) { Text($0) }
          }.frame(width: 230)
          Picker("Sort", selection: $sorting) {
            ForEach(
              [
                "Priority", "Deadline", "Qualification", "Employer", "Evidence match",
                "Technical match", "Education match", "Experience match", "Geographic eligibility",
                "Evidence completeness",
              ], id: \.self
            ) { Text($0) }
          }.frame(width: 165)
          Picker("View", selection: $viewMode) {
            if queueOnly { Text("Tasks").tag("Tasks") }
            Text("Cards").tag("Cards")
            Text("Table").tag("Table")
            if !queueOnly && !interviewOnly { Text("Board").tag("Board") }
          }.pickerStyle(.segmented).labelsHidden().frame(width: queueOnly ? 180 : 190)
        }.font(.system(size: 11))
        WrappingControls {
          WorkplaceFilter(selections: $workplaceFilters)
          MatchFilterControls(
            metric: $matchMetric, minimum: $matchMinimum, completeness: $matchCompleteness,
            eligibility: $matchEligibility)
        }
      } else {
        WrappingControls(spacing: 12) {
          TextField("Search employer or role", text: $search).textFieldStyle(.roundedBorder).frame(
            width: 230)
          Picker("View", selection: $viewMode) {
            Text("Cards").tag("Cards")
            Text("Table").tag("Table")
            Text("Board").tag("Board")
          }.pickerStyle(.segmented).labelsHidden().frame(width: 190)
          Menu("Board filters") {
            Picker("Lifecycle", selection: $lifecycle) {
              Text("All")
              ForEach(data.workflowIntelligence?.stages ?? []) { Text($0.label).tag($0.label) }
            }
            Picker("Readiness", selection: $status) {
              ForEach(
                [
                  "All", "Ready", "Documents approval", "Screening answers required",
                  "Remote confirmation", "Submitted",
                ], id: \.self
              ) { Text($0) }
            }
            Picker("Sort", selection: $sorting) {
              ForEach(["Priority", "Deadline", "Employer", "Evidence match"], id: \.self) {
                Text($0)
              }
            }
            Divider()
            ForEach(["remote", "hybrid", "onsite", "unspecified"], id: \.self) { arrangement in
              Toggle(
                arrangement.capitalized,
                isOn: Binding(
                  get: { workplaceFilters.split(separator: ",").contains(Substring(arrangement)) },
                  set: { on in
                    var n = workplaceFilters.split(separator: ",").map(String.init)
                    if on { n.append(arrangement) } else { n.removeAll { $0 == arrangement } }
                    workplaceFilters = n.joined(separator: ",")
                  }))
            }
            Button("Clear board filters") {
              search = ""
              lifecycle = "All"
              status = "All"
              priorityLevel = "All"
              focus = "All tasks"
              workplaceFilters = ""
              matchMinimum = 0
              matchCompleteness = "All"
              matchEligibility = "All"
            }
          }
        }
        WrappingControls(spacing: 8) {
          ForEach(PriorityTone.all) { tone in
            Button(
              "\(tone.label) · \(entries.filter{e in data.jobs.first{$0.id==e.jobId}?.actionPriority?.level==tone.level}.count)"
            ) { priorityLevel = priorityLevel == tone.level ? "All" : tone.level }.font(
              .system(size: 10, weight: .medium)
            ).tint(tone.color)
          }
          if priorityLevel != "All" { Button("All priorities") { priorityLevel = "All" } }
        }
      }
      GeometryReader { geometry in
        if viewMode == "Board" {
          ApplicationBoard(
            data: data, jobs: visible.compactMap { e in data.jobs.first { $0.id == e.jobId } })
        } else if geometry.size.width >= 900 {
          HSplitView {
            opportunityList(compact: false).frame(minWidth: 335, idealWidth: 470, maxWidth: 610)
            opportunityWorkspace.frame(minWidth: 335)
          }
        } else {
          opportunityList(compact: true)
        }
      }

      if queueOnly {
        WrappingControls {
          Button("Prepare next 3 eligible draft packages") {
            Task {
              _ = await store.action(["center-batch"])
              await store.regenerate()
            }
          }.disabled(data.documentSettings?.bulkPaused != false)
          if data.documentSettings?.bulkPaused != false {
            Button("Enable after sample approval") {
              Task {
                _ = await store.action(["bulk-enable"])
                await store.regenerate()
              }
            }
          }
          Text("Drafts always require individual approval.").font(.system(size: 10))
            .foregroundStyle(Theme.muted)
        }
      }
    }.padding(26).navigationTitle(
      interviewOnly ? "Interview Center" : queueOnly ? "Review Queue" : "Application Center"
    )
    .onReceive(NotificationCenter.default.publisher(for: SnapshotCapture.configurationNotification))
    { n in
      if SnapshotCapture.active, let c = n.object as? [String: String] {
        priorityLevel = c["priority"] ?? "All"
        lifecycle = c["lifecycle"] ?? "All"
        viewMode =
          c["centerMode"] == "Board"
          ? "Board" : c["centerMode"] == "Table" ? "Table" : queueOnly ? "Tasks" : "Cards"
        DispatchQueue.main.async { selected = visible.first?.jobId }
        if c["detailTarget"] == "checklist" {
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            NotificationCenter.default.post(name: .applySpaceReadinessTarget, object: "checklist")
          }
        }
      }
    }
    .sheet(isPresented: $compactDetail) {
      VStack(alignment: .trailing, spacing: 0) {
        Button("Done") { compactDetail = false }.padding(12)
        opportunityWorkspace
      }.frame(minWidth: 580, idealWidth: 720, minHeight: 420, idealHeight: 680).background(
        Theme.background)
    }
    .onChange(of: viewMode) { if !SnapshotCapture.active && !queueOnly { savedView = viewMode } }
    .onAppear {
      priorityLevel = initialPriority
      if !queueOnly && !interviewOnly { viewMode = savedView }
      if queueOnly { viewMode = "Tasks" }
      if selected == nil { selected = visible.first?.jobId }
    }
    .onChange(of: lifecycle) { selected = nil }.onChange(of: taskType) { selected = nil }.onChange(
      of: priorityLevel
    ) { selected = nil }.onChange(of: focus) { selected = nil }
  }
  private var taskCount: Int {
    visible.reduce(0) { total, entry in
      total + (data.jobs.first { $0.id == entry.jobId }?.workflow?.tasks.count ?? 0)
    }
  }
  private func taskLabel(_ kind: String) -> String {
    [
      "remote": "Remote", "academic": "Academic", "resume": "Résumé", "cover": "Cover letter",
      "screening": "Screening", "qualifications": "Qualifications",
      "supporting": "Missing information", "final": "Final approval", "deadline": "Deadlines",
      "followup": "Follow-ups",
    ][kind] ?? kind
  }
  @ViewBuilder private func opportunityList(compact: Bool) -> some View {
    if viewMode == "Table" {
      OpportunityRecordTable(
        jobs: visible.compactMap { e in data.jobs.first { $0.id == e.jobId } }, selection: $selected
      ) { id in select(id, compact) }
    } else {
      opportunityCards(compact: compact)
    }
  }
  private func opportunityCards(compact: Bool) -> some View {
    ScrollView {
      LazyVStack(spacing: 12) {
        HStack {
          Text("\(visible.count) opportunities\(queueOnly ? " · \(taskCount) tasks":"")").font(
            .system(size: 11, weight: .medium)
          ).foregroundStyle(Theme.muted)
          Spacer()
        }.padding(.vertical, 4)
        ForEach(visible) { e in
          if let j = data.jobs.first(where: { $0.id == e.jobId }) {
            VStack(alignment: .leading, spacing: 7) {
              if viewMode == "Tasks" {
                Button {
                  select(j.id, compact)
                } label: {
                  VStack(alignment: .leading, spacing: 6) {
                    HStack {
                      Text(j.company).bold()
                      Spacer()
                      PriorityBadge(priority: j.actionPriority, compact: true)
                    }
                    Text(j.title).lineLimit(2)
                    WrappingControls {
                      WorkplaceBadge(job: j)
                      RemoteEligibilityBadge(job: j)
                      Text(j.workflow?.stage ?? j.status)
                      Text(
                        j.score.map { String(format: "%.1f / 5 saved evaluation", $0) }
                          ?? "Not evaluated")
                    }
                  }.font(.system(size: 12)).padding(12).frame(
                    maxWidth: .infinity, alignment: .leading
                  ).background(Theme.card, in: RoundedRectangle(cornerRadius: 9))
                }.buttonStyle(.plain)
              } else {
                OpportunityQueueCard(job: j, entry: e, selected: selected == e.jobId) {
                  select(j.id, compact)
                }
              }
              CandidateMatchButton(job: j)
              if queueOnly {
                WrappingControls(spacing: 6) {
                  ForEach(j.workflow?.tasks ?? []) { task in
                    Button {
                      select(j.id, compact)
                      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        NotificationCenter.default.post(
                          name: .applySpaceReadinessTarget, object: task.target)
                      }
                    } label: {
                      Label(
                        task.label,
                        systemImage: task.state == "blocked" ? "exclamationmark.circle" : "circle"
                      ).font(.system(size: 11)).foregroundStyle(
                        task.state == "blocked" ? .orange : Theme.blue)
                    }.buttonStyle(.bordered).help("Resolve this task for \(j.company)")
                  }
                }.padding(.horizontal, 5).padding(.bottom, 8)
              }
            }
          }
        }
        if visible.isEmpty {
          ContentUnavailableView(
            queueOnly ? "No matching review tasks" : "No applications in this stage",
            systemImage: "checklist",
            description: Text("Adjust filters. All saved records remain available."))
        }
      }.padding(.trailing, compact ? 0 : 13).padding(.bottom, 15)
    }
  }
  private func select(_ id: String, _ compact: Bool) {
    selected = id
    if compact { compactDetail = true }
  }
  @ViewBuilder private var opportunityWorkspace: some View {
    if let id = selected, let j = data.jobs.first(where: { $0.id == id }),
      let e = data.center?.entries.first(where: { $0.jobId == id })
    {
      ScrollView {
        VStack(alignment: .leading, spacing: 17) {
          HStack {
            Text("OPPORTUNITY WORKSPACE").font(.system(size: 9, weight: .semibold)).tracking(1.4)
              .foregroundStyle(Theme.muted)
            Spacer()
            PriorityBadge(priority: j.actionPriority)
          }
          CandidateMatchButton(job: j)
          WorkplaceBadge(job: j)
          if interviewOnly {
            InterviewWorkspace(job: j)
          } else {
            CenterJobDetail(job: j, entry: e, next: next)
          }
        }.padding(22)
      }.background(Theme.card.opacity(0.45))
    } else {
      VStack(spacing: 15) {
        Image(systemName: "rectangle.stack.badge.checkmark").font(
          .system(size: 34, weight: .ultraLight)
        ).foregroundStyle(Theme.blue)
        Text("Make your next move intentional.").font(.system(size: 21, weight: .medium)).tracking(
          -0.4)
        Text(
          "Select an opportunity to review qualifications, materials, enrollment and screening answers."
        ).multilineTextAlignment(.center).font(.system(size: 12)).foregroundStyle(.secondary)
      }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.card.opacity(0.35))
    }
  }
  private func next() {
    guard let id = selected, let i = visible.firstIndex(where: { $0.jobId == id }), !visible.isEmpty
    else {
      selected = visible.first?.jobId
      return
    }
    selected = visible[(i + 1) % visible.count].jobId
  }
}

struct CenterJobDetail: View {
  @EnvironmentObject var store: Store
  let job: Job
  let entry: ReadinessEntry
  var next: () -> Void
  @State private var showPreflight = false
  @State private var showAnswers = false
  @State private var showInterview = false
  @State private var screening = false
  @State private var qualifications = false
  @State private var supporting = false
  @State private var finalReview = false
  @State private var notes = ""
  @State private var target = ""
  @State private var confirmWithdrawal = false
  @State private var remote = ""
  @State private var academic = ""
  @State private var deferDate = Date().addingTimeInterval(7 * 86400)
  private func save(deferUntil: String? = nil, skip: Bool? = nil) {
    var body: [String: Any] = [
      "key": entry.key, "screeningReviewed": screening, "remoteEvidence": remote,
      "academicEvidence": academic, "qualificationsReviewed": qualifications,
      "supportingReviewed": supporting, "finalReviewed": finalReview, "notes": notes,
    ]
    if let deferUntil { body["deferredUntil"] = deferUntil }
    if let skip { body["skipped"] = skip }
    Task {
      _ = await store.action(["center-review", job.id, centerJSON(body)])
      await store.regenerate()
    }
  }
  var body: some View {
    ScrollViewReader { proxy in
      VStack(alignment: .leading, spacing: 15) {
        Text(job.title).font(.system(size: 24, weight: .semibold)).tracking(-0.5)
        if let p = job.actionPriority {
          Text(p.reason).font(.system(size: 11)).foregroundStyle(p.tint)
          Text("Next action: \(p.nextAction)").font(.system(size: 12, weight: .medium))
            .foregroundStyle(Theme.blue)
        }
        HStack {
          Text(job.company).foregroundStyle(.secondary)
          Spacer()
          StatusPill(status: job.displayStatus)
        }
        WrappingControls {
          Button("Review & Apply", systemImage: "arrow.up.forward.app") { showPreflight = true }
            .buttonStyle(.borderedProminent)
          Button("Original posting") { store.open(job.url) }
          Button("Interview prep") { showInterview = true }
          Button(entry.withdrawn == true ? "Restore local application" : "Record withdrawal") {
            confirmWithdrawal = true
          }.help("Records your decision locally; does not contact the employer")
          if job.trackerNum != nil {
            Menu("Record outcome") {
              ForEach(
                ["Responded", "Assessment", "Interview", "Offer", "Hired", "Rejected"], id: \.self
              ) { outcome in
                Button(outcome) {
                  Task {
                    _ = await store.action(["status", job.id, outcome, job.status])
                    await store.regenerate()
                  }
                }
              }
            }
          }
        }
        Card {
          VStack(alignment: .leading, spacing: 9) {
            SectionHeader(
              title: "Application readiness",
              subtitle: "Evidence and explicit review · select an item to resolve it")
            ReadinessChecklist(entry: entry) { destination in
              if destination == "screening" {
                showAnswers = true
              } else {
                target = destination
                proxy.scrollTo(destination, anchor: .top)
              }
            }
            RemoteEligibilityBadge(job: job)
            Text("\(entry.ats.name) · \(entry.ats.message)").font(.system(size: 12))
              .foregroundStyle(.secondary)
            if entry.staleReview {
              Text(
                "The posting, profile, evaluation or document selection changed. Review this application again."
              ).foregroundStyle(.orange)
            }
            ForEach(entry.outdatedDocuments, id: \.self) { Text($0).foregroundStyle(.orange) }
            if entry.outdatedEvaluation {
              Text(
                "This evaluation contains an outdated graduation date. Reassess eligibility using your current reviewed profile."
              ).foregroundStyle(.orange)
            }
            Text(
              "Confirmed graduation: \(entry.profile). Enrollment and return-to-school remain separate requirements."
            ).font(.system(size: 12))
            Text("Employer evidence: \(job.remote.text)").font(.system(size: 12))
            Text("Academic: \(job.eligibility?.verdict ?? "Review the posting")").font(
              .system(size: 12))
            Text(
              "Compensation: \(job.salaryText) · Deadline: \(job.deadline ?? "Not advertised") · Start: \(job.start ?? "Not advertised")"
            ).font(.system(size: 12)).foregroundStyle(.secondary)
            if let a = job.eligibility {
              Text(
                "Duration: \(a.duration ?? "Not advertised") · Hours: \(a.hours ?? "Not advertised")"
              ).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if let evidence = job.eligibility?.evidence {
              DisclosureGroup("Posting eligibility evidence") {
                ForEach(evidence, id: \.self) {
                  Text($0).font(.system(size: 11)).textSelection(.enabled)
                }
              }
            }
          }
        }.id("checklist")
        Card {
          VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
              title: "Qualification evaluation",
              subtitle: job.score.map { String(format: "%.1f / 5 · source-backed draft", $0) }
                ?? "Evaluation pending")
            if let r = job.report {
              ForEach(r.strengths, id: \.self) { Text("• \($0)").font(.system(size: 12)) }
              ForEach(r.gaps, id: \.self) {
                Text("Review: \($0)").font(.system(size: 12)).foregroundStyle(.orange)
              }
              Button("Open complete evaluation") { store.openFile(r.path) }
            } else {
              Button("Evaluate this opportunity") {
                Task {
                  _ = await store.action(["evaluate-selected", job.id])
                  await store.regenerate()
                }
              }
            }
          }
        }
        ApplicationMaterialsView(job: job).id("documents")
        if !(store.data?.documents ?? []).contains(where: { $0.jobId == job.id }) {
          Button("Prepare résumé and cover letter drafts") {
            Task {
              _ = await store.action(["materials", job.id])
              await store.regenerate()
            }
          }.disabled(
            job.reportNum == nil
              || (job.remote.verdict != "eligible" && entry.remoteEvidence.isEmpty)
              || job.remoteEligibility?.state == "ineligible" || job.expired == true)
        }
        Card {
          VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
              title: "Application-specific review",
              subtitle: "Confirm evidence and screening answers before filling")
            if job.remote.verdict != "eligible" {
              TextField(
                "Employer evidence confirming fully remote work from your configured state",
                text: $remote, axis: .vertical
              ).textFieldStyle(.roundedBorder).id("remote")
            }
            if ["Internship", "Graduate program"].contains(job.category ?? "")
              || entry.outdatedEvaluation
            {
              TextField(
                "Academic / graduation / enrollment evidence reviewed for this employer",
                text: $academic, axis: .vertical
              ).textFieldStyle(.roundedBorder).id("academic")
            }
            Toggle(
              "I reviewed required qualifications and source-backed evidence", isOn: $qualifications
            ).toggleStyle(.checkbox).id("qualifications")
            Toggle(
              "I checked supporting document requirements; none remain missing", isOn: $supporting
            ).toggleStyle(.checkbox).id("supporting")
            Button("Screening answers · \(entry.answerCount) confirmed") { showAnswers = true }
            Toggle(
              "I reviewed the employer's required screening questions and my answers",
              isOn: $screening
            ).toggleStyle(.checkbox)
            Text(
              "Authorization, sponsorship, legal, consent and demographic questions require personal review on every application. Unknown facts stay blank."
            ).font(.system(size: 11)).foregroundStyle(.secondary)
            Toggle(
              "I completed the final application review, including exact approved files",
              isOn: $finalReview
            ).toggleStyle(.checkbox).id("final")
            Text(
              "These confirmations apply to the current posting, profile and selected document revisions. Later changes invalidate them."
            ).font(.system(size: 11)).foregroundStyle(Theme.muted)
            TextField("Private application notes", text: $notes, axis: .vertical).textFieldStyle(
              .roundedBorder)
            HStack {
              Button("Save review") { save() }
              Button("Approve to apply") { Task { _ = await store.action(["approve", job.id]) } }
                .disabled(!entry.ready)
            }
            Divider()
            HStack {
              DatePicker("Defer until", selection: $deferDate, displayedComponents: .date)
              Button("Defer") {
                save(deferUntil: centerDateKey(deferDate))
                next()
              }
            }
            HStack {
              Button(entry.skipped ? "Return to queue" : "Skip in queue") {
                save(skip: !entry.skipped)
                next()
              }
              Button("Next opportunity") { next() }
            }
          }
        }
        Card {
          VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "Application history", subtitle: job.workflow?.stage ?? job.status)
            Text(job.notes ?? "No tracker notes recorded.").font(.system(size: 12))
            ForEach((entry.history ?? []) + (entry.confirmations ?? [])) { item in
              Text("\(item.at) · \(item.text)").font(.system(size: 11)).textSelection(.enabled)
            }
            if (entry.confirmations ?? []).isEmpty {
              Text("No document-specific submission receipt recorded.").font(.system(size: 11))
                .foregroundStyle(Theme.muted)
            }
            Text("Follow-up: \(entry.followupDue ?? "No reminder set")").font(.system(size: 12))
            Button("Edit follow-up reminder and draft") { showInterview = true }
          }
        }.id("followup")
      }.onReceive(NotificationCenter.default.publisher(for: .applySpaceReadinessTarget)) { n in
        if let destination = n.object as? String {
          if destination == "screening" {
            showAnswers = true
          } else {
            proxy.scrollTo(destination, anchor: .top)
          }
        }
      }
      .onAppear { loadReview() }.onChange(of: job.id) { loadReview() }.onChange(of: entry.key) {
        loadReview()
      }
      .confirmationDialog(
        entry.withdrawn == true
          ? "Restore this application locally?" : "Record that you withdrew this application?",
        isPresented: $confirmWithdrawal
      ) {
        Button("Confirm local record") {
          Task {
            _ = await store.action([
              "center-withdraw", job.id,
              centerJSON(["withdrawn": entry.withdrawn != true, "confirmed": true]),
            ])
            await store.regenerate()
          }
        }
      } message: {
        Text(
          "This changes only ApplySpace's local lifecycle. Complete any employer-side withdrawal yourself. Existing tracker and document history are preserved."
        )
      }
      .sheet(isPresented: $showPreflight) { CenterPreflight(job: job).environmentObject(store) }
      .sheet(isPresented: $showAnswers) {
        AnswerLibraryView(data: store.data, jobID: job.id).environmentObject(store).frame(
          minWidth: 650, minHeight: 450)
      }
      .sheet(isPresented: $showInterview) {
        ScrollView { InterviewWorkspace(job: job).padding(22) }.frame(minWidth: 650, minHeight: 500)
      }
    }
  }
  private func loadReview() {
    qualifications = entry.qualificationsReviewed ?? false
    supporting = entry.supportingReviewed ?? false
    finalReview = entry.finalReviewed ?? false
    notes = entry.notes ?? ""
    screening = entry.screeningReviewed
    remote = entry.remoteEvidence
    academic = entry.academicEvidence
  }
}

struct CenterPreflight: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  let job: Job
  @State private var inspect = false
  @State private var submitted = false
  @State private var showFiles = false
  @State private var reviewedKey = ""
  @State private var reviewedToken = ""
  private var entry: ReadinessEntry? { store.data?.center?.entries.first { $0.jobId == job.id } }
  private var plan: UploadPlan? { store.data?.documentUploads?.first { $0.jobId == job.id } }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 15) {
        HStack {
          Text("Review & Apply · \(job.company)").font(.title2.bold())
          Spacer()
          Button("Done") { dismiss() }
        }
        Text("Exact upload selection").font(.headline)
        if let p = plan {
          ForEach(p.files) { f in
            VStack(alignment: .leading) {
              Text("\(f.label) · approved v\(f.revision) · \(f.format.uppercased())").bold()
              Text(f.name)
              Text(f.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
          }
          ForEach(p.errors, id: \.self) { Text($0).foregroundStyle(.orange) }
        } else {
          Text("No current approved upload package.").foregroundStyle(.orange)
        }
        Button("Preview files / employer format requirements…") { showFiles = true }
        if let e = entry {
          ForEach(e.blockers, id: \.self) {
            Text("Review required: \($0)").foregroundStyle(.orange)
          }
          Text(e.ats.message).foregroundStyle(.secondary)
          Text(
            "Verified contact fields and exact confirmed answers can be prepared without AI. Review all values in the browser before filling. No file is attached automatically when opening a form."
          ).font(.system(size: 12))
          Toggle(
            "I reviewed this file list and will review each answer before filling", isOn: $inspect
          ).toggleStyle(.checkbox)
          Button(
            e.ready ? "Open supported application preparation" : "Open employer form for inspection"
          ) {
            Task {
              let r = await store.action(["center-handoff", job.id, reviewedKey])
              if r.ok { store.open(r.path) }
            }
          }.disabled(!inspect)
          Divider()
          Text("After you personally submit on the employer website").font(.headline)
          Toggle(
            "I personally submitted this application using exactly the listed approved files",
            isOn: $submitted
          ).toggleStyle(.checkbox)
          Button("Record manual submission and document versions") {
            guard plan != nil else { return }
            Task {
              _ = await store.action([
                "center-record-submitted", job.id,
                centerJSON(["key": reviewedKey, "token": reviewedToken, "confirmed": submitted]),
              ])
              await store.regenerate()
              submitted = false
            }
          }.disabled(
            !inspect || !submitted || !e.ready || plan?.ready != true || job.status != "Evaluated")
        }
        Spacer()
      }.padding(22)
    }.frame(minWidth: 650, idealWidth: 800, minHeight: 450, idealHeight: 650)
      .onChange(of: inspect) {
        if inspect {
          reviewedKey = entry?.key ?? ""
          reviewedToken = plan?.token ?? ""
        }
      }
      .onChange(of: entry?.key) {
        inspect = false
        submitted = false
      }
      .onChange(of: plan?.token) {
        inspect = false
        submitted = false
      }
      .sheet(isPresented: $showFiles) { UploadReviewView(job: job).environmentObject(store) }
  }
}

extension Notification.Name {
  static let applySpaceReadinessTarget = Notification.Name("ApplySpaceReadinessTarget")
}

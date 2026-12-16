import SwiftUI
import Quartz

struct DocumentPreview: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView { let v = QLPreviewView(frame: .zero, style: .normal)!; v.autostarts = true; v.previewItem = url as NSURL; return v }
    func updateNSView(_ view: QLPreviewView, context: Context) { view.previewItem = url as NSURL }
}

import PDFKit
import AppKit

struct FaithfulPDFPreview: NSViewRepresentable {
    let path: String
    func makeNSView(context: Context) -> PDFView {
        let view = PDFView(); view.autoScales = true; view.displayMode = .singlePageContinuous
        view.document = PDFDocument(url: URL(fileURLWithPath: path)); return view
    }
    func updateNSView(_ view: PDFView, context: Context) {
        let url = URL(fileURLWithPath: path)
        if view.document?.documentURL != url { view.document = PDFDocument(url: url) }
    }
}

struct DocumentCustomizationSettings: View {
    @EnvironmentObject var store: Store
    var data: AppData
    var body: some View {
        Card { VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Document customization").font(.system(size: 14, weight: .semibold))
                Picker("Mode", selection: Binding(get: { data.documentSettings?.mode ?? "conservative" }, set: { mode in Task { _ = await store.action(["document-mode", mode]); await store.regenerate() } })) {
                    Text("Original").tag("original"); Text("Conservative · default").tag("conservative"); Text("Targeted").tag("targeted")
                }.labelsHidden().frame(width: 250)
                Spacer()
                Pill(text: data.documentSettings?.bulkPaused != false ? "Bulk preparation paused" : "Batch drafts enabled", color: data.documentSettings?.bulkPaused != false ? .orange : .teal)
            }
            Text(ApplySpaceWorkspace.portable ? "Original preserves the imported Word file exactly. Conservative and Targeted replace only explicit employer or role placeholders; other wording stays unchanged. Every version requires your review and approval." : "Original keeps the résumé unchanged. Conservative makes restrained edits and reorders relevant source content. Targeted permits additional emphasis while preserving the Word design. Every document remains a draft until you approve its reviewed version.").font(.system(size: 11)).foregroundStyle(.secondary)
            Text(data.documentSettings?.bulkPaused != false ? "Sample review is required before batch preparation. Original Word masters stay unchanged." : "Batch preparation creates drafts only. Every document still requires individual review and approval.").font(.system(size: 11)).foregroundStyle(.secondary)
        } }
    }
}

struct MasterDocumentReview: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let documentID: String
    @State private var busy = false
    @State private var confirmApproval = false
    @State private var approvalToken = ""
    @State private var confirmRestore = false
    private var doc: ReviewDocument? { store.data?.documents?.first { $0.id == documentID } }
    func action(_ args: [String]) {
        busy = true
        Task { _ = await store.action(args); await store.regenerate(); busy = false }
    }
    func export(_ path: String) {
        let source = URL(fileURLWithPath: path), panel = NSSavePanel()
        panel.nameFieldStringValue = source.lastPathComponent
        panel.title = "Export reviewed document"
        guard panel.runModal() == .OK, let target = panel.url, target != source else { return }
        do {
            if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
            try FileManager.default.copyItem(at: source, to: target)
            store.flash("Document exported. Nothing was submitted.")
        } catch { store.flash("Export failed: \(error.localizedDescription)") }
    }
    var body: some View {
        VStack(spacing: 12) {
            if let d = doc {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(d.label) · \(d.company)").font(.headline)
                        Text("\(d.title) · \(d.mode.capitalized) · revision \(d.revision) · \(d.status)").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if busy { ProgressView().controlSize(.small) }
                    Button("Done") { dismiss() }
                }
                HStack {
                    Button("Restore original wording") { confirmRestore = true }
                    Button("Regenerate this document") { action(["document-generate", d.jobId, d.kind]) }
                    Spacer()
                    DocumentActionsMenu(doc: d)
                    Button(d.approved ? "Approved" : "Approve document") { approvalToken = d.docxHash + ":" + d.pdfHash; confirmApproval = true }.disabled(d.approved || d.needsRefresh)
                }.controlSize(.small).disabled(busy)
                if d.needsRefresh { Text(d.syncMessage ?? "Saved Word edits automatically refresh the PDF. Review the synchronized pair before approving.").font(.system(size: 12)).foregroundStyle(.orange) }
                HSplitView {
                    VStack { Text("Original master").font(.system(size: 12, weight: .semibold)); FaithfulPDFPreview(path: d.masterPdf).id(d.masterPdf) }
                    VStack { Text("Customized draft · \(d.pages) page\(d.pages == 1 ? "" : "s")").font(.system(size: 12, weight: .semibold)); FaithfulPDFPreview(path: d.pdf).id(d.pdf) }
                }.frame(minHeight: 400)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Changes and reasons").font(.system(size: 13, weight: .semibold))
                        if d.changes.isEmpty { Text("No wording or ordering changes. This is an exact copy of the original Word master.").font(.system(size: 12)) }
                        ForEach(Array(d.changes.enumerated()), id: \.offset) { _, change in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(change.label).font(.system(size: 12, weight: .semibold))
                                Text(change.reason).font(.system(size: 11)).foregroundStyle(.secondary)
                                Text("Original").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                                change.segments.filter { $0.kind != "added" }.reduce(Text("")) { result, segment in
                                    result + Text(segment.text).foregroundColor(segment.kind == "removed" ? .red : .primary).strikethrough(segment.kind == "removed")
                                }.font(.system(size: 11)).textSelection(.enabled)
                                Text("Customized").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                                change.segments.filter { $0.kind != "removed" }.reduce(Text("")) { result, segment in
                                    result + Text(segment.text).foregroundColor(segment.kind == "added" ? .green : .primary)
                                }.font(.system(size: 11)).textSelection(.enabled)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 190)
                Text("Approval applies only to these document bytes and this application. It never submits an application. Confirm geographic and academic eligibility separately.").font(.system(size: 10)).foregroundStyle(.secondary)
            } else { Text("Document not found. Refresh the application."); Button("Done") { dismiss() } }
        }.padding(18).frame(minWidth: 1120, minHeight: 840)
        .confirmationDialog("Approve this reviewed document?", isPresented: $confirmApproval) {
            if let d = doc { Button("I reviewed this version — approve") { action(["document-approve", d.id, approvalToken]) } }
        } message: { Text("Confirm that you reviewed the wording, original comparison and final PDF. Nothing will be submitted.") }
        .confirmationDialog("Restore the original master wording?", isPresented: $confirmRestore) {
            if let d = doc { Button("Restore in a new draft") { action(["document-restore", d.id]) } }
        } message: { Text("The current version remains in history. Only this document is restored, and it will need review again.") }
    }
}

struct DocumentLibraryView: View {
    @EnvironmentObject var store: Store
    var data: AppData
    @State private var selection: String?
    @State private var priorityLevel="All"
    @State private var focus="All tasks"
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Document review").font(.system(size: 25, weight: .bold))
                Text(ApplySpaceWorkspace.portable ? "Compare drafts with your imported Word masters. Review both formats before approving each version; bulk preparation remains paused." : "Compare each draft with your original Word master. Bulk preparation is paused while you review the corrected samples.").font(.system(size: 12)).foregroundStyle(.secondary)
                PriorityControls(priorities:(data.documents ?? []).compactMap{doc in data.jobs.first{$0.id==doc.jobId}?.actionPriority},level:$priorityLevel,focus:$focus)
                DocumentCustomizationSettings(data: data)
                ForEach((data.documents ?? []).filter{doc in matchesPriority(data.jobs.first{$0.id==doc.jobId}?.actionPriority,level:priorityLevel,focus:focus)}.sorted{a,b in (data.jobs.first{$0.id==a.jobId}?.sortPriority ?? 2)>(data.jobs.first{$0.id==b.jobId}?.sortPriority ?? 2)}) { doc in
                    Card { HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 7) {
                            PriorityBadge(priority:data.jobs.first{$0.id==doc.jobId}?.actionPriority)
                            Text("\(doc.label) · \(doc.company)").font(.system(size: 15, weight: .semibold))
                            Text(doc.title).font(.system(size: 12))
                            Text("\(doc.mode.capitalized) · v\(doc.revision) · \(doc.pages) page\(doc.pages == 1 ? "" : "s") · \(doc.changes.count) changes").font(.system(size: 11)).foregroundStyle(.secondary)
                            if let job = data.jobs.first(where: { $0.id == doc.jobId }) {
                                Text("\(job.remote.text)\(job.eligibility.map { " · " + $0.verdict } ?? "")").font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Pill(text: doc.status.capitalized, color: doc.approved ? .green : .orange)
                        Button("Compare & review") { selection = doc.id }
                        DocumentActionsMenu(doc: doc)
                    } }
                }
                if (data.documents ?? []).isEmpty { Text("No master-based drafts yet. Prepare an evaluated state-confirmed role to create a package.").foregroundStyle(.secondary) }
            }.padding(22)
        }.navigationTitle("Documents")
        .sheet(isPresented: Binding(get: { selection != nil }, set: { if !$0 { selection = nil } })) {
            if let id = selection { MasterDocumentReview(documentID: id).environmentObject(store) }
        }
    }
}

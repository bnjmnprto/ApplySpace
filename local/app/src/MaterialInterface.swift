import SwiftUI
import AppKit

struct DocumentActionsMenu: View {
    @EnvironmentObject var store: Store
    let doc: ReviewDocument
    @State private var preview: String?
    @State private var showHistory = false
    func edit() { Task { let r = await store.action(["document-edit", doc.id]); if r.ok, let path = r.path { store.openFile(path) } } }
    func export(_ path: String) {
        let source=URL(fileURLWithPath:path), panel=NSSavePanel(); panel.nameFieldStringValue=URL(fileURLWithPath:doc.docx).deletingPathExtension().lastPathComponent + "." + source.pathExtension
        guard panel.runModal() == .OK, let target=panel.url, target != source else { return }
        do { if FileManager.default.fileExists(atPath:target.path) { try FileManager.default.removeItem(at:target) }; try FileManager.default.copyItem(at:source,to:target) } catch { store.flash("Export failed: \(error.localizedDescription)") }
    }
    var body: some View {
        Menu("Files") {
            Section("PDF") {
                Button("Preview PDF") { preview=doc.pdf }
                Button("Edit content and refresh PDF…") { edit() }
                Button("Export PDF…") { export(doc.pdf) }.disabled(doc.needsRefresh)
                Button("Open PDF") { store.openFile(doc.pdf) }
            }
            Section("DOCX") {
                Button("Preview DOCX") { preview=doc.docx }
                Button("Edit Word content…") { edit() }
                Button("Export DOCX…") { export(doc.docx) }
                Button("Open DOCX") { edit() }
            }
            Divider()
            Button("Synchronize PDF from Word") { Task { _ = await store.action(["document-refresh",doc.id]); await store.regenerate() } }
            Button("Previous versions…") { showHistory=true }
            Button("Show current files in Finder") { store.reveal(doc.docx) }
        }.menuStyle(.borderlessButton).fixedSize()
        .sheet(isPresented: Binding(get:{preview != nil},set:{if !$0 {preview=nil}})) {
            if let path=preview { VStack { HStack { Text(URL(fileURLWithPath:path).lastPathComponent).font(.headline); Spacer(); Button("Done") { preview=nil } }.padding(); DocumentPreview(url:URL(fileURLWithPath:path)) }.frame(minWidth:700,minHeight:700) }
        }
        .sheet(isPresented:$showHistory) {
            VStack(alignment:.leading,spacing:14) {
                HStack { Text("\(doc.label) revision history").font(.headline); Spacer(); Button("Done") { showHistory=false } }
                Text("Previous versions are retained privately and are excluded from upload selection.").foregroundStyle(.secondary)
                List(doc.history ?? []) { version in
                    HStack { Text("v\(version.revision) · \(version.status)"); Spacer(); Button("View PDF") { store.openFile(version.pdf) }; Button("Reveal files") { store.reveal(version.docx) } }
                }
            }.padding(20).frame(minWidth:650,minHeight:420)
        }
    }
}

struct ApplicationMaterialsView: View {
    @EnvironmentObject var store: Store
    let job: Job
    @State private var review: String?
    @State private var showUploads=false
    private var docs: [ReviewDocument] { store.data?.documents?.filter{$0.jobId == job.id} ?? [] }
    var body: some View {
        Card(padding:14) {
            VStack(alignment:.leading,spacing:12) {
                Label("Application materials",systemImage:"doc.richtext").font(.system(size:13,weight:.semibold))
                Text("PDF and DOCX share one reviewed version. Saved edits require a new approval.").font(.system(size:11)).foregroundStyle(.secondary)
                ForEach(docs) { doc in
                    HStack(alignment:.center,spacing:10) {
                        Image(systemName:"doc.on.doc.fill").foregroundStyle(doc.kind == "cover" ? .purple : .blue)
                        VStack(alignment:.leading,spacing:3) {
                            Text(doc.label).font(.system(size:12,weight:.semibold))
                            Text("PDF + DOCX").font(.system(size:10)).foregroundStyle(.secondary)
                            PriorityBadge(priority:job.actionPriority,compact:true)
                            Text("v\(doc.revision) · \(doc.status.capitalized)").font(.system(size:10)).foregroundStyle(doc.approved ? .green : .orange)
                        }
                        Spacer()
                        Button("Review") { review=doc.id }.controlSize(.small)
                        DocumentActionsMenu(doc:doc)
                    }
                }
                if docs.isEmpty {
                    if job.materials.isEmpty { Text("Prepare documents after evaluation.").font(.system(size:11)).foregroundStyle(.secondary) }
                    ForEach(Array(Set(job.materials.map(\.kind))).sorted(),id:\.self) { kind in
                        HStack { Text(kind); Spacer(); Menu("Files") { ForEach(job.materials.filter{$0.kind == kind}) { file in Button(file.name) {store.openFile(file.path)} } } }
                    }
                    if !job.materials.isEmpty { Text("Legacy files need master-based preparation and approval before upload.").font(.system(size:11)).foregroundStyle(.orange) }
                } else {
                    Divider()
                    Button("Review files for upload…") { showUploads=true }.controlSize(.small)
                    Button("Run independent quality auditor") { Task { _ = await store.action(["quality-audit",job.id]); await store.regenerate() } }.disabled((store.data?.documents?.filter {$0.jobId == job.id}.count ?? 0) == 0)
            Text("Approved PDF is the default. DOCX or both formats require an explicit employer instruction.").font(.system(size:10)).foregroundStyle(.secondary)
                }
            }
        }
        .sheet(isPresented:Binding(get:{review != nil},set:{if !$0 {review=nil}})) { if let id=review {MasterDocumentReview(documentID:id).environmentObject(store)} }
        .sheet(isPresented:$showUploads) { UploadReviewView(job:job).environmentObject(store) }
    }
}

struct UploadReviewView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let job: Job
    @State private var editingKind: String?
    private var plan: UploadPlan? {store.data?.documentUploads?.first{$0.jobId == job.id}}
    func export() {
        guard let p=plan,p.ready else {return}
        let panel=NSOpenPanel();panel.title="Choose a folder for the approved upload package";panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=true
        guard panel.runModal() == .OK, let folder=panel.url else{return}
        Task {let r=await store.action(["upload-export",job.id,p.token,folder.path]);if r.ok,let path=r.path {store.openFile(path)}}
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {Text("Files for \(job.company)").font(.headline);Spacer();Button("Done"){dismiss()}}
            Text("Review the exact files before attaching them to the employer's form. Nothing is uploaded or submitted here.").foregroundStyle(.secondary)
            HStack {Button("Résumé format requirements…"){editingKind="resume"};Button("Cover letter requirements…"){editingKind="cover"}}
            if let p=plan {
                ForEach(p.files) { file in
                    Card {VStack(alignment:.leading,spacing:6) {HStack {Text("\(file.label) · \(file.format.uppercased()) · approved v\(file.revision)").fontWeight(.semibold);Spacer();Button("Preview"){store.openFile(file.path)}};Text(file.name).textSelection(.enabled);Text(file.path).font(.system(size:10)).foregroundStyle(.secondary).textSelection(.enabled)}}
                }
                ForEach(p.errors,id:\.self) {Text($0).foregroundStyle(.orange)}
                if !p.ready {Text("Uploads are blocked until every selected document is current, synchronized and approved.").font(.system(size:12)).foregroundStyle(.secondary)}
                Spacer()
                Text("Any edit, new revision, approval change or format change invalidates this selection. Older versions are never substituted.").font(.system(size:11)).foregroundStyle(.secondary)
                Button("Export these approved upload files…"){export()}.disabled(!p.ready)
            } else {Text("No approved document package is available.").foregroundStyle(.orange);Spacer()}
        }.padding(22).frame(minWidth:800,minHeight:520)
        .sheet(isPresented:Binding(get:{editingKind != nil},set:{if !$0 {editingKind=nil}})) {
            if let kind=editingKind { UploadRequirementEditor(jobId:job.id,kind:kind,rule:kind == "resume" ? plan?.requirements.resume : plan?.requirements.cover).environmentObject(store) }
        }
    }
}

struct UploadRequirementEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let jobId: String
    let kind: String
    let rule: UploadRule?
    @State private var format="pdf"
    @State private var evidence=""
    @State private var include=true
    var body: some View {
        VStack(alignment:.leading,spacing:16) {
            Text(kind == "resume" ? "Employer résumé requirements" : "Employer cover-letter requirements").font(.headline)
            if kind == "cover" {Toggle("Include cover letter",isOn:$include)}
            Picker("Required format",selection:$format) {Text("PDF · default").tag("pdf");Text("DOCX required by employer").tag("docx");Text("Both explicitly required").tag("both")}
            TextField("Employer instruction or form requirement",text:$evidence)
            Text("Supporting both formats does not mean the employer requires both. Record the explicit instruction to override PDF.").font(.system(size:12)).foregroundStyle(.secondary)
            HStack {Spacer();Button("Cancel"){dismiss()};Button("Save requirements") {let value:[String:Any]=["format":format,"evidence":evidence,"include":include];if let bytes=try? JSONSerialization.data(withJSONObject:value),let json=String(data:bytes,encoding:.utf8) {Task {let r=await store.action(["upload-requirement",jobId,kind,json]);if r.ok {dismiss()}}}}.disabled(format != "pdf" && evidence.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)}
        }.padding(22).frame(width:620).onAppear {format=rule?.format ?? "pdf";evidence=rule?.evidence ?? "";include=rule?.include ?? true}
    }
}

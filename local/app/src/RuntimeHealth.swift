import SwiftUI

struct RuntimeHealth: View {
  var processingActive = false
  @State private var confirmUpdate = false
  @State private var updating = false
  @State private var updateMessage = ""
  private let checks: [(String, Bool, String)] = [
    (
      "Local engine",
      FileManager.default.fileExists(atPath: careerOpsRoot + "/local/tools/app-data.mjs"),
      "Reinstall the matching app/Engine if missing."
    ),
    (
      "Node.js", nodePath() != nil,
      "Required for local records and discovery; bundled in the preview."
    ),
    (
      "Word PDF renderer",
      FileManager.default.isExecutableFile(
        atPath: "/Applications/LibreOffice.app/Contents/MacOS/soffice"),
      "Portable rendering requires LibreOffice and matching source fonts. Your personal development renderer may be available separately."
    ),
  ]
  var body: some View {
    DisclosureGroup("Runtime & dependency status") {
      VStack(alignment: .leading, spacing: 10) {
        ForEach(checks, id: \.0) { item in
          Label(
            item.0 + ": " + (item.1 ? "Available" : "Check setup"),
            systemImage: item.1 ? "checkmark.circle" : "exclamationmark.triangle")
          Text(item.2).font(.caption).foregroundStyle(.secondary)
        }
        Text(
          "Provider authentication and included usage are checked separately. No model, email or search request is made by this status display."
        ).font(.caption)
        Button("Reveal private workspace in Finder") {
          NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: careerOpsRoot)])
        }
        Text(
          "For complete local removal, stop processing, verify a backup, quit both apps and remove this workspace in Finder. App updates and uninstalling the binary preserve your data by default."
        ).font(.caption).foregroundStyle(.secondary)
        if ApplySpaceWorkspace.portable && !ApplySpaceWorkspace.demo {
          Divider()
          Text("Manual Engine update").font(.headline)
          Text(
            "Install only the Engine shipped inside this app bundle. Its manifest is checked, a verified private data backup is created, and previous code is retained for rollback. Candidate data is preserved. Quit and reopen after updating."
          ).font(.caption)
          Button(updating ? "Updating locally…" : "Install bundled Engine update…") {
            confirmUpdate = true
          }.disabled(processingActive || updating)
          if !updateMessage.isEmpty { Text(updateMessage).font(.caption).textSelection(.enabled) }
        }
      }
    }.confirmationDialog(
      "Install the bundled Engine into this workspace?", isPresented: $confirmUpdate
    ) {
      Button("Back up and update Engine") { Task { await updateEngine() } }
    } message: {
      Text(
        "Stop search, email and document processing first. This does not download software or contact a provider."
      )
    }
  }
  @MainActor private func updateEngine() async {
    guard !processingActive, let source = Bundle.main.resourceURL?.appendingPathComponent("Engine"),
      let node = nodePath()
    else { return }
    updating = true
    defer { updating = false }
    do {
      let input: [String: Any] = [
        "source": source.path, "root": careerOpsRoot, "confirmed": true,
        "backupFolder": NSHomeDirectory()
          + "/Library/Application Support/ApplySpace/Backups/BeforeEngineUpdate",
      ]
      let result = try await MailProcessRunner().run(
        executable: node,
        args: [source.appendingPathComponent("local/tools/engine-update.mjs").path],
        input: try JSONSerialization.data(withJSONObject: input), root: careerOpsRoot, timeout: 180)
      let value = (try JSONSerialization.jsonObject(with: result.output)) as? [String: Any]
      updateMessage =
        value?["message"] as? String != nil
        ? (value?["message"] as? String ?? "")
        : value?["ok"] as? Bool == true
          ? "Engine updated. Private data backup: " + (value?["dataBackup"] as? String ?? "")
            + ". Quit and reopen ApplySpace."
          : value?["message"] as? String ?? "Update refused; existing code and data were preserved."
    } catch { updateMessage = "Update failed; review the retained private backup before retrying." }
  }
}

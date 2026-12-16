import AppKit
import CryptoKit
import Foundation
import Security
import SwiftUI

struct MailProvider: Identifiable {
  var id: String
  var name: String
  var symbol: String
  var help: String
  var security: String
  var oauth: Bool
  static let all = [
    MailProvider(
      id: "gmail", name: "Gmail", symbol: "g.circle",
      help:
        "Requires your registered Google desktop OAuth client, enabled Gmail API and consent for read-only mail. Public distribution may require Google verification.",
      security: "https://myaccount.google.com/permissions", oauth: true),
    MailProvider(
      id: "yahoo", name: "Yahoo Mail", symbol: "y.circle",
      help:
        "Generate an app password in Yahoo Account Security. Availability depends on your account; use the app password, not your normal password.",
      security: "https://login.yahoo.com/account/security", oauth: false),
    MailProvider(
      id: "outlook", name: "Outlook / Hotmail", symbol: "envelope.circle",
      help:
        "Requires a registered Microsoft public desktop client with delegated Mail.Read permission and a localhost redirect. Organization consent rules may apply.",
      security: "https://account.live.com/consent/Manage", oauth: true),
    MailProvider(
      id: "microsoft365", name: "Microsoft 365", symbol: "building.2",
      help:
        "Requires Microsoft public-client registration and delegated Mail.Read consent. Your administrator may need to approve access.",
      security: "https://myapplications.microsoft.com/", oauth: true),
    MailProvider(
      id: "icloud", name: "iCloud Mail", symbol: "icloud",
      help:
        "Enable two-factor authentication and generate an app-specific password under Sign-In and Security. The encrypted IMAP server is configured automatically.",
      security: "https://account.apple.com/", oauth: false),
    MailProvider(
      id: "imap", name: "Other email (IMAP)", symbol: "envelope",
      help:
        "Enter your provider's encrypted IMAP server. TLS certificate verification cannot be disabled. Only read-only INBOX access is used.",
      security: "https://support.apple.com/guide/mail/add-email-accounts-mail35803/mac",
      oauth: false),
  ]
}
struct MailAccount: Codable, Identifiable {
  var id = UUID().uuidString
  var provider: String
  var address: String
  var host = ""
  var port = 993
  var enabled = true
  var authorized = false
  var status = "Not connected"
  var lastSync: String?
  var error: String?
  var lookbackDays = 14
  var cursor: [String: String] = [:]
  var clientId = ""
  var identityVerified = false
  var name: String { MailProvider.all.first { $0.id == provider }?.name ?? provider }
}
struct MailEvent: Codable, Identifiable {
  var id: String
  var semantic: String
  var accountIds: [String]
  var jobId: String
  var company: String
  var title: String
  var trackerNum: Int?
  var category: String
  var from: String
  var subject: String
  var snippet: String
  var receivedAt: String?
  var confidence: String
  var evidence: [String]
  var untrusted: Bool
}
struct NativeMailProposal: Codable, Identifiable {
  var id: String
  var messageId: String
  var jobId: String
  var trackerNum: Int
  var company: String
  var title: String
  var fromStatus: String
  var toStatus: String
  var evidence: [String]
  var category: String
  var status: String
}
struct MailSyncHistory: Codable, Identifiable {
  var id = UUID().uuidString
  var accountId: String
  var at: String
  var status: String
  var read: Int
  var relevant: Int
  var detail: String
}
struct MailState: Codable {
  var version = 1
  var accounts: [MailAccount] = []
  var messages: [MailEvent] = []
  var proposals: [NativeMailProposal] = []
  var history: [MailSyncHistory] = []
  var automatic = false
  var onLaunch = false
  var intervalMinutes = 30
  var automaticBlocked = false
  var retentionDays = 0
}
@MainActor final class EmailCoordinator: ObservableObject {
  @Published var storageLocked = false
  @Published var state = MailState()
  @Published var busy = false { didSet { publishStatus() } }
  @Published var stopping = false
  @Published var message = ""
  @Published var revision = 0
  private var operation: Task<Void, Never>?
  private let runner = MailProcessRunner()
  private var timer: Timer?
  private var nextAutomatic = Date.distantFuture
  let root: String
  init(root: String = careerOpsRoot) {
    self.root = root
    load()
    publishStatus()
    NotificationCenter.default.addObserver(
      forName: NSApplication.willTerminateNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        self?.runner.cancel()
        self?.operation?.cancel()
      }
    }
    if !SnapshotCapture.active {
      timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
        Task { @MainActor in self?.tick() }
      }
      if state.onLaunch && state.accounts.contains(where: { $0.authorized && $0.enabled })
        && !state.automaticBlocked
      {
        sync()
      }
    }
  }
  private var directory: URL { URL(fileURLWithPath: root).appendingPathComponent("local/email") }
  private func storageKey(create: Bool) throws -> SymmetricKey {
    if let data = try? MailKeychain.get("correspondence-encryption-key", root: root) {
      return SymmetricKey(data: data)
    }
    guard create else {
      throw MailFailure(
        message:
          "Email archive could not be unlocked. Reconnect Keychain access; existing encrypted data was preserved."
      )
    }
    let key = SymmetricKey(size: .bits256)
    let data = key.withUnsafeBytes { Data($0) }
    try MailKeychain.put(data, account: "correspondence-encryption-key", root: root)
    return key
  }
  private func load() {
    if ApplySpaceWorkspace.demo {
      if let data = try? Data(contentsOf: URL(fileURLWithPath: root + "/local/demo-email.json")),
        let value = try? JSONDecoder().decode(MailState.self, from: data)
      {
        state = value
      }
      return
    }
    let file = directory.appendingPathComponent("state.enc")
    guard FileManager.default.fileExists(atPath: file.path) else { return }
    do {
      let box = try AES.GCM.SealedBox(combined: Data(contentsOf: file))
      state = try JSONDecoder().decode(
        MailState.self, from: AES.GCM.open(box, using: storageKey(create: false)))
      for i in state.accounts.indices where state.accounts[i].status == "Syncing" {
        state.accounts[i].status = "Interrupted — sync explicitly"
      }
    } catch {
      storageLocked = true
      message =
        "Email data could not be decrypted. The original encrypted archive was preserved; unlock Keychain or restore a backup."
    }
  }
  func save() {
    guard !SnapshotCapture.active, !storageLocked, !ApplySpaceWorkspace.demo else { return }
    do {
      try FileManager.default.createDirectory(
        at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      let data = try JSONEncoder().encode(state)
      let box = try AES.GCM.seal(data, using: storageKey(create: true))
      try box.combined!.write(to: directory.appendingPathComponent("state.enc"), options: .atomic)
      try FileManager.default.setAttributes(
        [.posixPermissions: 0o600], ofItemAtPath: directory.appendingPathComponent("state.enc").path
      )
      revision += 1
      publishStatus()
    } catch {
      message =
        "Email changes could not be saved securely. Existing records were retained. Check Keychain access and disk space."
    }
  }
  func applyRetention() {
    guard !busy, state.retentionDays > 0 else { return }
    let cutoff = Date().addingTimeInterval(-Double(state.retentionDays) * 86400)
    let formatter = ISO8601DateFormatter()
    let removed = Set(
      state.messages.filter { value in
        guard let text = value.receivedAt, let date = formatter.date(from: text) else {
          return false
        }
        return date < cutoff
      }.map { $0.id })
    state.messages.removeAll { removed.contains($0.id) }
    state.proposals.removeAll { removed.contains($0.messageId) }
    save()
    message =
      "Removed \(removed.count) old local messages and their local proposals. Employer mail and tracker history were unchanged. Unknown message dates were retained."
  }
  func exportCorrespondence(to url: URL) {
    do {
      try JSONEncoder().encode(state).write(to: url, options: .atomic)
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
      message =
        "Private local email export saved. It contains correspondence and addresses, but no Keychain credentials. Review it before sharing."
    } catch { message = "Private correspondence export could not be saved." }
  }
  func updateSettings(reactivateAutomatic: Bool = false) {
    state.intervalMinutes = max(5, min(1440, state.intervalMinutes))
    nextAutomatic = Date().addingTimeInterval(Double(state.intervalMinutes) * 60)
    if state.automatic && reactivateAutomatic { state.automaticBlocked = false }
    save()
  }
  private var lastCommand = ""
  private func publishStatus() {
    guard !SnapshotCapture.active, !ApplySpaceWorkspace.demo else { return }
    let folder = URL(fileURLWithPath: root + "/local/email")
    try? FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let value: [String: Any] = [
      "busy": busy, "stopping": stopping, "pid": ProcessInfo.processInfo.processIdentifier,
      "updatedAt": Date().timeIntervalSince1970,
    ]
    if let data = try? JSONSerialization.data(withJSONObject: value) {
      try? data.write(to: folder.appendingPathComponent("status.json"), options: .atomic)
      try? FileManager.default.setAttributes(
        [.posixPermissions: 0o600], ofItemAtPath: folder.appendingPathComponent("status.json").path)
    }
  }
  private func tick() {
    if let raw = try? Data(contentsOf: URL(fileURLWithPath: root + "/local/email/control.json")),
      let object = (try? JSONSerialization.jsonObject(with: raw)) as? [String: String],
      let nonce = object["nonce"], nonce != lastCommand
    {
      lastCommand = nonce
      if object["action"] == "stop" && busy { stop() }
    }

    guard !busy, state.automatic, !state.automaticBlocked, Date() >= nextAutomatic else { return }
    sync()
  }
  func stop() {
    stopping = true
    state.automaticBlocked = true
    runner.cancel()
    operation?.cancel()
    message = "Stopping email synchronization…"
    save()
  }
  func cancelConnection() {
    runner.cancel()
    operation?.cancel()
    message = "Connection cancelled. No account was connected."
  }
  private func python() -> String? {
    let paths: [String?] = [
      Bundle.main.resourceURL?.appendingPathComponent("Runtime/python/bin/python3").path,
      ProcessInfo.processInfo.environment["APPLYSPACE_PYTHON"],
      NSHomeDirectory()
        + "/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/bin/python3",
      "/usr/bin/python3",
    ]
    return paths.compactMap { $0 }.first { FileManager.default.isExecutableFile(atPath: $0) }
  }
  private func json(_ value: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: value)
  }
  private func dictionaries(_ output: Data) -> [[String: Any]] {
    output.split(separator: 10).compactMap {
      (try? JSONSerialization.jsonObject(with: Data($0))) as? [String: Any]
    }
  }
  private func invoke(
    _ script: String, _ input: Any, oauth: Bool = false, onLine: (@Sendable (Data) -> Void)? = nil
  ) async throws -> MailProcessResult {
    if script != "classify.mjs"
      && FileManager.default.fileExists(atPath: root + "/local/update.lock")
    {
      throw MailFailure(
        message: "Wait for the Engine update or its recovery to finish before processing email.")
    }
    let executable = script.hasSuffix(".py") ? python() : nodePath()
    if Task.isCancelled && script != "classify.mjs" {
      throw MailFailure(message: "Synchronization cancelled; completed work is retained.")
    }
    guard let executable else {
      throw MailFailure(
        message:
          "The bundled email runtime is unavailable. Reinstall ApplySpace or check dependency status."
      )
    }
    return try await runner.run(
      executable: executable, args: [root + "/local/tools/email/" + script], input: try json(input),
      root: root, timeout: oauth ? 200 : 180, onLine: onLine)
  }
  func connect(_ account: MailAccount, password: String, clientSecret: String) {
    guard !busy, !SnapshotCapture.active, !storageLocked, !ApplySpaceWorkspace.demo else {
      message = "Demo mode uses synthetic correspondence. Real account access is disabled."
      return
    }
    busy = true
    stopping = false
    message = "Connecting…"
    operation = Task {
      defer {
        busy = false
        stopping = false
        operation = nil
      }
      do {
        var account = account
        if let previous = state.accounts.first(where: { $0.id == account.id }),
          previous.host != account.host || previous.port != account.port
            || previous.lookbackDays != account.lookbackDays
            || previous.provider != account.provider
        {
          account.cursor = [:]
        }
        var secret: [String: Any]
        if MailProvider.all.first(where: { $0.id == account.provider })?.oauth == true {
          guard !account.clientId.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw MailFailure(
              message:
                "OAuth registration is required. Enter the registered desktop client ID; no provider connection is claimed yet."
            )
          }
          let result = try await invoke(
            "oauth.mjs",
            [
              "provider": account.provider, "address": account.address,
              "clientId": account.clientId, "clientSecret": clientSecret,
            ], oauth: true,
            onLine: { line in
              if let object = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
                object["type"] as? String == "authorization", let text = object["url"] as? String,
                let url = URL(string: text), url.scheme == "https",
                ["accounts.google.com", "login.microsoftonline.com"].contains(url.host ?? "")
              {
                Task { @MainActor in NSWorkspace.shared.open(url) }
              }
            })
          let lines = dictionaries(result.output)
          guard let tokens = lines.first(where: { $0["type"] as? String == "tokens" }),
            let value = tokens["secret"] as? [String: Any]
          else {
            throw MailFailure(
              message: lines.last?["message"] as? String
                ?? "Authorization cancelled or failed. Verify client registration and consent.")
          }
          secret = value
          guard tokens["address"] as? String != nil else {
            throw MailFailure(
              message:
                "The provider's mailbox identity could not be verified. No account was connected; review read-only consent and identity scopes."
            )
          }
          if let address = tokens["address"] as? String {
            if let original = state.accounts.first(where: { $0.id == account.id }),
              original.address.lowercased() != address.lowercased()
            {
              throw MailFailure(
                message:
                  "Reconnect using the original email address. Add a separate account for a different identity."
              )
            }
            account.address = address
            account.identityVerified = true
          }
        } else {
          guard !password.isEmpty else {
            throw MailFailure(message: "Enter the provider's app-specific password.")
          }
          secret = ["password": password]
        }
        if Task.isCancelled { throw MailFailure(message: "Connection cancelled.") }
        let result = try await invoke(
          "transport.py",
          [
            "account": try JSONSerialization.jsonObject(with: JSONEncoder().encode(account)),
            "secret": secret, "mode": "test",
          ])
        let lines = dictionaries(result.output)
        guard result.code == 0, lines.contains(where: { $0["type"] as? String == "tested" }) else {
          throw MailFailure(
            message: lines.last?["message"] as? String ?? "Read-only connection test failed.")
        }
        if Task.isCancelled { throw MailFailure(message: "Connection cancelled.") }
        try MailKeychain.put(try json(secret), account: account.id, root: root)
        account.authorized = true
        account.status = "Connected — On Demand"
        account.error = nil
        if let i = state.accounts.firstIndex(where: { $0.id == account.id }) {
          state.accounts[i] = account
        } else {
          state.accounts.append(account)
        }
        save()
        message = "Connected and tested read-only. No messages have been synchronized."
      } catch { message = error.localizedDescription }
    }
  }
  func test(_ account: MailAccount) {
    guard !busy, !ApplySpaceWorkspace.demo else { return }
    busy = true
    operation = Task {
      defer {
        busy = false
        operation = nil
      }
      do {
        let secret = try await credentials(account)
        let r = try await invoke(
          "transport.py",
          [
            "account": try JSONSerialization.jsonObject(with: JSONEncoder().encode(account)),
            "secret": secret, "mode": "test",
          ])
        guard r.code == 0 else {
          throw MailFailure(
            message: dictionaries(r.output).last?["message"] as? String ?? "Connection failed")
        }
        message = "Read-only connection succeeded."
      } catch { message = error.localizedDescription }
    }
  }
  private func credentials(_ account: MailAccount) async throws -> [String: Any] {
    guard
      var secret =
        (try JSONSerialization.jsonObject(with: MailKeychain.get(account.id, root: root)))
        as? [String: Any]
    else { throw MailFailure(message: "Reconnect this account.") }
    if account.provider == "gmail" || account.provider == "outlook"
      || account.provider == "microsoft365",
      (secret["expires_at"] as? Double ?? 0) < Date().timeIntervalSince1970 * 1000 + 60000
    {
      secret["mode"] = "refresh"
      let r = try await invoke("oauth.mjs", secret)
      guard
        let refreshed = dictionaries(r.output).first(where: { $0["type"] as? String == "tokens" })?[
          "secret"] as? [String: Any]
      else {
        throw MailFailure(message: "Authorization expired or was revoked. Reconnect this account.")
      }
      secret = refreshed
      try MailKeychain.put(try json(secret), account: account.id, root: root)
    }
    return secret
  }
  func sync(_ accountId: String? = nil) {
    guard !busy, !SnapshotCapture.active, !storageLocked, !ApplySpaceWorkspace.demo else {
      message = "Demo mode uses synthetic correspondence. Real account access is disabled."
      return
    }
    busy = true
    stopping = false
    state.automaticBlocked = false
    let accounts = state.accounts.filter {
      $0.authorized && $0.enabled && (accountId == nil || $0.id == accountId)
    }
    operation = Task {
      defer {
        busy = false
        stopping = false
        operation = nil
        nextAutomatic = Date().addingTimeInterval(Double(state.intervalMinutes) * 60)
        save()
      }
      for account in accounts {
        if Task.isCancelled { break }
        await syncOne(account)
      }
      if stopping {
        message =
          "Email sync stopped. Completed correspondence is preserved; automatic restart is paused."
      } else {
        message =
          accounts.isEmpty
          ? "Connect and enable an account before syncing."
          : "Email synchronization finished. Suggested tracker changes still require approval."
      }
    }
  }
  private func syncOne(_ account: MailAccount) async {
    guard let index = state.accounts.firstIndex(where: { $0.id == account.id }) else { return }
    state.accounts[index].status = "Syncing"
    let started = ISO8601DateFormatter().string(from: Date())
    var read = 0
    var relevant = 0
    do {
      let secret = try await credentials(account)
      let r = try await invoke(
        "transport.py",
        [
          "account": try JSONSerialization.jsonObject(with: JSONEncoder().encode(account)),
          "secret": secret, "mode": "sync",
        ])
      let lines = dictionaries(r.output)
      let messages = lines.compactMap { $0["type"] as? String == "message" ? $0["message"] : nil }
      read = messages.count
      let data = try Data(contentsOf: URL(fileURLWithPath: root + "/local/app/data.json"))
      let snapshot = try JSONSerialization.jsonObject(with: data) as? [String: Any]
      let oldCount = state.messages.count
      if !messages.isEmpty {
        let classificationInput: [String: Any] = [
          "messages": messages, "jobs": snapshot?["jobs"] ?? [],
          "existing": try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(state.messages)), "accountId": account.id,
        ]
        guard let node = nodePath() else {
          throw MailFailure(message: "Local classifier runtime missing")
        }
        let raw = try json(classificationInput)
        let workspace = root
        let classified = try await Task.detached {
          try await MailProcessRunner().run(
            executable: node, args: [workspace + "/local/tools/email/classify.mjs"], input: raw,
            root: workspace, timeout: 15)
        }.value
        let object = try JSONSerialization.jsonObject(with: classified.output) as? [String: Any]
        if let object {
          state.messages = try JSONDecoder().decode(
            [MailEvent].self, from: json(object["messages"] ?? []))
          let proposals = try JSONDecoder().decode(
            [NativeMailProposal].self, from: json(object["proposals"] ?? []))
          for proposal in proposals where !state.proposals.contains(where: { $0.id == proposal.id })
          { state.proposals.append(proposal) }
        }
      }
      relevant = state.messages.count - oldCount
      if let completed = lines.first(where: { $0["type"] as? String == "completed" }),
        !Task.isCancelled
      {
        let raw = completed["cursor"] as? [String: Any] ?? [:]
        state.accounts[index].cursor = raw.mapValues { String(describing: $0) }
        state.accounts[index].lastSync = ISO8601DateFormatter().string(from: Date())
        state.accounts[index].status =
          (completed["moreAvailable"] as? Bool == true)
          ? "Connected — more mail available; sync again" : "Connected — On Demand"
        state.accounts[index].error = nil
        state.history.insert(
          MailSyncHistory(
            accountId: account.id, at: started, status: "Completed", read: read, relevant: relevant,
            detail: "Unmatched personal mail was discarded; duplicates were merged."), at: 0)
      } else if Task.isCancelled || stopping {
        state.accounts[index].status = "Stopped — sync explicitly"
        state.history.insert(
          MailSyncHistory(
            accountId: account.id, at: started, status: "Stopped", read: read, relevant: relevant,
            detail: "Completed messages retained; cursor not advanced."), at: 0)
      } else {
        throw MailFailure(
          message: lines.last?["message"] as? String
            ?? "Connection interrupted. Reconnect or retry; completed messages were retained.")
      }
    } catch {
      state.accounts[index].status =
        Task.isCancelled ? "Stopped — sync explicitly" : "Needs attention"
      state.accounts[index].error = Task.isCancelled ? nil : error.localizedDescription
      state.history.insert(
        MailSyncHistory(
          accountId: account.id, at: started, status: "Error", read: read, relevant: relevant,
          detail: error.localizedDescription), at: 0)
    }
    state.history = Array(state.history.prefix(250))
    save()
  }
  func toggle(_ account: MailAccount) {
    guard !busy, let i = state.accounts.firstIndex(where: { $0.id == account.id }) else { return }
    state.accounts[i].enabled.toggle()
    state.accounts[i].status = state.accounts[i].enabled ? "Connected — On Demand" : "Paused"
    save()
  }
  func disconnect(_ account: MailAccount, remove: Bool) {
    guard !busy else { return }
    do {
      try MailKeychain.remove(account.id, root: root)
      if remove {
        state.accounts.removeAll { $0.id == account.id }
        let removed = Set(state.messages.filter { $0.accountIds == [account.id] }.map { $0.id })
        state.messages = state.messages.compactMap { value in
          var value = value
          value.accountIds.removeAll { $0 == account.id }
          return value.accountIds.isEmpty ? nil : value
        }
        state.proposals.removeAll { removed.contains($0.messageId) }
        state.history.removeAll { $0.accountId == account.id }
      } else if let i = state.accounts.firstIndex(where: { $0.id == account.id }) {
        state.accounts[i].authorized = false
        state.accounts[i].status = "Disconnected"
        state.accounts[i].enabled = false
      }
      save()
      message =
        "Local credentials removed. Revoke provider consent or app passwords in the provider's account settings if needed."
    } catch { message = error.localizedDescription }
  }
  func approve(_ proposal: NativeMailProposal) {
    guard !busy, !SnapshotCapture.active, !storageLocked, !ApplySpaceWorkspace.demo else {
      message = "Demo mode uses synthetic correspondence. Real account access is disabled."
      return
    }
    busy = true
    operation = Task {
      defer {
        busy = false
        operation = nil
      }
      do {
        let r = try await invoke(
          "approve.mjs",
          [
            "proposal": try JSONSerialization.jsonObject(with: JSONEncoder().encode(proposal)),
            "confirmed": true,
          ])
        let object = (try? JSONSerialization.jsonObject(with: r.output)) as? [String: Any]
        guard r.code == 0 else {
          throw MailFailure(
            message: object?["message"] as? String ?? "Tracker refused a stale or invalid change.")
        }
        if let i = state.proposals.firstIndex(where: { $0.id == proposal.id }) {
          state.proposals[i].status = "approved"
        }
        save()
        message = "Approved tracker update recorded. No email was changed or sent."
      } catch { message = error.localizedDescription }
    }
  }
  func dismiss(_ proposal: NativeMailProposal) {
    if let i = state.proposals.firstIndex(where: { $0.id == proposal.id }) {
      state.proposals[i].status = "dismissed"
      save()
    }
  }
}

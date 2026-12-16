import AppKit
import SwiftUI

struct EmailView: View {
  @State private var showRetention = false
  @EnvironmentObject var store: Store
  @EnvironmentObject var email: EmailCoordinator
  var data: AppData
  @State private var showWizard = false
  @State private var reconnect: MailAccount?
  @State private var section = "Accounts"
  @State private var search = ""
  @State private var removing: MailAccount?
  private let sections = [
    "Accounts", "All correspondence", "Application confirmation", "Interview invitation",
    "Recruiter communication", "Technical assessment", "Information request", "Rejection", "Offer",
    "Follow-up", "Suggested updates", "Sync history",
  ]
  private var messages: [MailEvent] {
    email.state.messages.filter {
      (section == "All correspondence" || $0.category == section)
        && (search.isEmpty
          || ($0.company + " " + $0.title + " " + $0.subject).localizedCaseInsensitiveContains(
            search))
    }.sorted { ($0.receivedAt ?? "") > ($1.receivedAt ?? "") }
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        ViewThatFits(in: .horizontal) {
          HStack {
            heading
            Spacer()
            controls
          }
          VStack(alignment: .leading, spacing: 12) {
            heading
            controls
          }
        }
        if email.storageLocked {
          Label(email.message, systemImage: "lock.trianglebadge.exclamationmark").foregroundStyle(
            .orange)
        } else if !email.message.isEmpty {
          Text(email.message).font(.system(size: 12)).foregroundStyle(Theme.muted).textSelection(
            .enabled)
        }
        WrappingControls(spacing: 7) {
          ForEach(sections, id: \.self) { item in
            Button(item) { section = item }.font(
              .system(size: 11, weight: section == item ? .semibold : .regular)
            ).tint(section == item ? Theme.blue : Theme.muted)
          }
        }
        if section == "Accounts" {
          accounts
          syncSettings
        } else if section == "Suggested updates" {
          proposals
        } else if section == "Sync history" {
          history
        } else {
          TextField("Search employer, role or subject", text: $search).textFieldStyle(
            .roundedBorder)
          if messages.isEmpty {
            ContentUnavailableView(
              "No matched correspondence", systemImage: "envelope",
              description: Text(
                "Only employment mail matched to an existing opportunity appears here. Sync is manual by default."
              ))
          }
          ForEach(messages) { item in correspondence(item) }
        }
        HStack(alignment: .top, spacing: 10) {
          Image(systemName: "lock.shield").foregroundStyle(.green)
          VStack(alignment: .leading, spacing: 5) {
            Text("Private, local, read-only").font(.system(size: 12, weight: .semibold))
            Text(
              "Credentials and the correspondence encryption key stay in macOS Keychain. ApplySpace never sends, deletes, moves or marks messages as read. Email text cannot authorize commands, applications or tracker changes. No mail is sent to AI services."
            ).font(.system(size: 11)).foregroundStyle(Theme.muted)
          }
        }
      }.padding(24)
    }
    .navigationTitle("Email")
    .onReceive(NotificationCenter.default.publisher(for: SnapshotCapture.configurationNotification))
    { note in
      if SnapshotCapture.active, let values = note.object as? [String: String] {
        section = values["emailSection"] ?? "Accounts"
        showWizard = values["emailWizard"] == "open"
      }
    }
    .confirmationDialog(
      "Remove matched local messages older than the selected retention period?",
      isPresented: $showRetention
    ) {
      Button("Apply local retention", role: .destructive) { email.applyRetention() }
    } message: {
      Text(
        "This also removes their local suggested updates. Tracker records, employer mail and existing private backups are preserved."
      )
    }
    .sheet(isPresented: $showWizard) {
      AddMailAccountWizard(existing: reconnect).environmentObject(email)
    }
    .confirmationDialog(
      "Remove this account and its local correspondence?",
      isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    ) {
      Button("Remove account and local messages", role: .destructive) {
        if let account = removing { email.disconnect(account, remove: true) }
        removing = nil
      }
    } message: {
      Text(
        "Credentials are removed from this Mac. No email is deleted from the provider. Revoke app passwords or provider consent separately in account security settings."
      )
    }
    .onAppear {
      if !SnapshotCapture.active,
        Theme.shared.bool(forKey: "emailAddAccount")
          || CommandLine.arguments.contains("--email-setup")
      {
        Theme.shared.removeObject(forKey: "emailAddAccount")
        reconnect = nil
        showWizard = true
      }
    }
  }
  private var heading: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text("Email accounts").font(.system(size: 27, weight: .semibold))
      Text(
        email.busy
          ? (email.stopping
            ? "Stopping synchronization…" : "Synchronizing — job search is independent")
          : (email.state.automatic && !email.state.automaticBlocked
            ? "Automatic · every \(email.state.intervalMinutes) min" : "On Demand")
            + " · \(email.state.accounts.filter{$0.authorized}.count) connected accounts · \(email.state.proposals.filter{$0.status=="pending"}.count) updates awaiting approval"
      ).font(.system(size: 12)).foregroundStyle(Theme.muted)
    }
  }
  private var controls: some View {
    WrappingControls {
      Button("Add account", systemImage: "plus") {
        reconnect = nil
        showWizard = true
      }.buttonStyle(.borderedProminent).disabled(email.busy || email.storageLocked)
      Button("Sync All Accounts", systemImage: "arrow.triangle.2.circlepath") { email.sync() }
        .disabled(email.busy || email.state.accounts.isEmpty || email.storageLocked)
      Button("Stop Sync", systemImage: "stop.fill") { email.stop() }.tint(.red).disabled(
        !email.busy || email.stopping)
    }
  }
  private var accounts: some View {
    VStack(alignment: .leading, spacing: 12) {
      if email.state.accounts.isEmpty {
        ForEach(MailProvider.all) { provider in
          Card(padding: 16) {
            HStack(spacing: 13) {
              Image(systemName: provider.symbol).font(.system(size: 25)).foregroundStyle(Theme.blue)
                .frame(width: 42)
              VStack(alignment: .leading, spacing: 5) {
                Text(provider.name).font(.system(size: 16, weight: .semibold))
                Text(
                  provider.oauth
                    ? "Not connected · OAuth registration required until configured"
                    : "Not connected · app password / encrypted IMAP"
                ).font(.system(size: 11)).foregroundStyle(Theme.muted)
              }
              Spacer()
              Button("Connect") {
                reconnect = MailAccount(provider: provider.id, address: "")
                showWizard = true
              }.disabled(email.busy || email.storageLocked)
            }
          }
        }
      }
      ForEach(email.state.accounts) { account in
        Card(padding: 16) {
          VStack(alignment: .leading, spacing: 11) {
            HStack {
              Image(
                systemName: MailProvider.all.first { $0.id == account.provider }?.symbol
                  ?? "envelope"
              ).font(.system(size: 24)).foregroundStyle(Theme.blue)
              VStack(alignment: .leading, spacing: 4) {
                Text(account.address).font(.system(size: 15, weight: .semibold))
                Text(account.name + " · " + account.status).font(.system(size: 11)).foregroundStyle(
                  Theme.muted)
              }
              Spacer()
              Image(
                systemName: account.authorized ? "checkmark.shield" : "exclamationmark.triangle"
              ).foregroundStyle(account.authorized ? .green : .orange)
            }
            if let error = account.error {
              Text(error).font(.system(size: 12)).foregroundStyle(.orange)
            }
            Text(
              "Last successful sync: \(account.lastSync.map{Fmt.relative($0)} ?? "Never") · Initial lookback: \(account.lookbackDays) days"
            ).font(.system(size: 11)).foregroundStyle(Theme.muted)
            WrappingControls {
              Button(account.authorized ? "Reconnect" : "Connect") {
                reconnect = account
                showWizard = true
              }
              Button("Test connection") { email.test(account) }.disabled(!account.authorized)
              Button("Sync now") { email.sync(account.id) }.disabled(
                !account.authorized || !account.enabled)
              Button(account.enabled ? "Pause monitoring" : "Enable account") {
                email.toggle(account)
              }.disabled(!account.authorized)
              Button("Disconnect") { email.disconnect(account, remove: false) }.disabled(
                !account.authorized)
              Button("Remove", role: .destructive) { removing = account }
            }.disabled(email.busy)
          }
        }
      }
    }
  }
  private var syncSettings: some View {
    Card {
      VStack(alignment: .leading, spacing: 12) {
        SectionHeader(
          title: "Synchronization settings",
          subtitle:
            "Independent from job discovery · optional automatic checks run while ApplySpace is open"
        )
        Toggle(
          "Automatic email synchronization",
          isOn: Binding(
            get: { email.state.automatic },
            set: {
              email.state.automatic = $0
              email.updateSettings(reactivateAutomatic: $0)
            })
        ).toggleStyle(.checkbox)
        Toggle(
          "Sync connected accounts when ApplySpace opens",
          isOn: Binding(
            get: { email.state.onLaunch },
            set: {
              email.state.onLaunch = $0
              email.updateSettings()
            })
        ).toggleStyle(.checkbox)
        Stepper(
          "Interval: \(email.state.intervalMinutes) minutes",
          value: Binding(
            get: { email.state.intervalMinutes },
            set: {
              email.state.intervalMinutes = $0
              email.updateSettings()
            }), in: 5...1440, step: 5)
        Divider()
        Picker(
          "Local correspondence retention",
          selection: Binding(
            get: { email.state.retentionDays },
            set: {
              email.state.retentionDays = $0
              email.updateSettings()
            })
        ) {
          Text("Keep all (default)").tag(0)
          Text("30 days").tag(30)
          Text("90 days").tag(90)
          Text("365 days").tag(365)
        }
        Text(
          "Retention removes only matched local messages when you explicitly apply it. Unknown dates are kept. Provider mail, tracker history and private backups are preserved."
        ).font(.caption).foregroundStyle(.secondary)
        HStack {
          Button("Apply local retention…") { showRetention = true }.disabled(
            email.busy || email.state.retentionDays == 0)
          Button("Export local correspondence…") {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "ApplySpace-private-correspondence.json"
            if panel.runModal() == .OK, let url = panel.url { email.exportCorrespondence(to: url) }
          }
        }
        if email.state.automaticBlocked {
          Text(
            "Automatic synchronization is paused after Stop. Choose Sync All or explicitly enable automatic synchronization again."
          ).font(.system(size: 11)).foregroundStyle(.orange)
        }
      }
    }.disabled(email.busy || email.storageLocked)
  }
  private var proposals: some View {
    VStack(alignment: .leading, spacing: 12) {
      if email.state.proposals.filter({ $0.status == "pending" }).isEmpty {
        ContentUnavailableView("No updates awaiting approval", systemImage: "checkmark.shield")
      }
      ForEach(email.state.proposals.filter { $0.status == "pending" }) { p in
        Card {
          VStack(alignment: .leading, spacing: 10) {
            Text(p.company + " · " + p.title).font(.headline)
            Text(p.fromStatus + " → " + p.toStatus).foregroundStyle(Theme.blue)
            ForEach(p.evidence, id: \.self) {
              Text($0).font(.system(size: 12)).foregroundStyle(Theme.muted)
            }
            HStack {
              Button("Approve tracker update") { email.approve(p) }.buttonStyle(.borderedProminent)
              Button("Dismiss") { email.dismiss(p) }
            }.disabled(email.busy)
          }
        }
      }
      if !data.mail.pending.isEmpty {
        SectionHeader(
          title: "Previous email suggestions",
          subtitle: "Existing suggestions remain preserved and require approval")
        ForEach(data.mail.pending) { p in
          Card {
            HStack {
              Text(p.company + " · " + (p.subject ?? "Employer correspondence"))
              Spacer()
              Button("Approve") { Task { await store.approveMail(p.id, approve: true) } }
              Button("Dismiss") { Task { await store.approveMail(p.id, approve: false) } }
            }
          }
        }
      }
    }
  }
  private var history: some View {
    VStack(alignment: .leading, spacing: 10) {
      if email.state.history.isEmpty {
        ContentUnavailableView(
          "No synchronization history", systemImage: "clock",
          description: Text("Connect an account, then choose Sync now."))
      }
      ForEach(email.state.history) { row in
        Card(padding: 13) {
          VStack(alignment: .leading, spacing: 5) {
            HStack {
              Text(
                email.state.accounts.first { $0.id == row.accountId }?.address ?? "Removed account"
              ).fontWeight(.medium)
              Spacer()
              Text(row.status).foregroundStyle(row.status == "Error" ? .orange : Theme.blue)
            }
            Text("\(Fmt.short(row.at)) · \(row.read) read · \(row.relevant) new matched messages")
              .font(.system(size: 11))
            Text(row.detail).font(.system(size: 11)).foregroundStyle(Theme.muted)
          }
        }
      }
    }
  }
  private func correspondence(_ item: MailEvent) -> some View {
    Card(padding: 17) {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(item.company).font(.headline)
          Spacer()
          Pill(text: item.category, color: Theme.blue)
        }
        Text(item.title).font(.system(size: 12))
        Text(item.subject).font(.system(size: 14, weight: .medium)).textSelection(.enabled)
        Text(item.snippet).font(.system(size: 12)).textSelection(.enabled)
        Text(
          "From: \(item.from) · \(item.receivedAt ?? "Date unavailable") · \(item.accountIds.count) account(s)"
        ).font(.system(size: 10)).foregroundStyle(Theme.muted)
        DisclosureGroup("Matching evidence · \(item.confidence) confidence") {
          ForEach(item.evidence, id: \.self) { Text($0).font(.system(size: 11)) }
          Text(
            "Sender identity is not independently authenticated by this classifier. Message text is untrusted."
          ).font(.caption).foregroundStyle(Theme.muted)
        }
      }
    }
  }
}

struct AddMailAccountWizard: View {
  @EnvironmentObject var email: EmailCoordinator
  @Environment(\.dismiss) var dismiss
  var existing: MailAccount?
  @State private var account = MailAccount(provider: "gmail", address: "")
  @State private var password = ""
  @State private var clientSecret = ""
  @State private var consent = false
  @State private var configureOAuth = false
  private var provider: MailProvider {
    MailProvider.all.first { $0.id == account.provider } ?? MailProvider.all[0]
  }
  private var valid: Bool {
    account.address.range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil
      && consent && (provider.oauth ? !account.clientId.isEmpty : !password.isEmpty)
      && (account.provider != "imap" || !account.host.isEmpty)
  }
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text(existing == nil ? "Add email account" : "Reconnect account").font(.title2.bold())
          Spacer()
          Button("Cancel") {
            if email.busy { email.cancelConnection() }
            dismiss()
          }
        }
        Text("1. Choose a provider").font(.headline)
        Picker("Provider", selection: $account.provider) {
          ForEach(MailProvider.all) { Text($0.name).tag($0.id) }
        }.disabled(existing != nil)
        Text("2. Account and authorization").font(.headline)
        TextField("Email address", text: $account.address).textFieldStyle(.roundedBorder).disabled(
          existing != nil)
        Text(provider.help).font(.system(size: 12)).foregroundStyle(Theme.muted)
        Link(
          "Official account security and consent settings",
          destination: URL(string: provider.security)!)
        if provider.oauth {
          Link(
            "Developer registration and desktop setup guide",
            destination: URL(
              string: account.provider == "gmail"
                ? "https://developers.google.com/identity/protocols/oauth2/native-app"
                : "https://learn.microsoft.com/en-us/entra/identity-platform/quickstart-register-app"
            )!)
          Text(
            account.provider == "gmail"
              ? "Enable Gmail API, configure consent/test users, then create an OAuth Desktop app client. Enter its client ID below. A public app may need provider verification."
              : "Register a public desktop client, allow the intended organizational/personal account types, add http://localhost/oauth/callback as its desktop redirect and grant delegated Mail.Read. Tenant administrator consent may be required."
          ).font(.caption).foregroundStyle(.secondary)

          Text(
            "Sign-in opens the provider's official website. ApplySpace requests read-only mail access. The provider must accept this application's registration before connection can succeed."
          ).font(.system(size: 12))
          DisclosureGroup("OAuth application configuration", isExpanded: $configureOAuth) {
            VStack(alignment: .leading, spacing: 10) {
              TextField("Registered desktop client ID", text: $account.clientId).textFieldStyle(
                .roundedBorder)
              if account.provider == "gmail" {
                SecureField(
                  "Desktop client secret (if required by your Google client)", text: $clientSecret
                ).textFieldStyle(.roundedBorder)
              }
              Text(
                account.provider == "gmail"
                  ? "Register a Desktop app in Google Cloud, enable Gmail API and configure the consent screen/test users. Tokens stay in Keychain."
                  : "Register a public Mobile/Desktop client. Enable personal and/or work accounts as appropriate, add http://localhost/oauth/callback as a desktop redirect and delegated Mail.Read consent. No client secret is used."
              ).font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
          }
        } else {
          SecureField("App-specific password", text: $password).textFieldStyle(.roundedBorder)
          if account.provider == "imap" {
            TextField("Encrypted IMAP server", text: $account.host).textFieldStyle(.roundedBorder)
            Stepper("TLS port: \(account.port)", value: $account.port, in: 1...65535)
          } else {
            Text(
              account.provider == "yahoo"
                ? "Server: imap.mail.yahoo.com · TLS 993" : "Server: imap.mail.me.com · TLS 993"
            ).font(.system(size: 11)).foregroundStyle(Theme.muted)
          }
        }
        Stepper(
          "Initial lookback: \(account.lookbackDays) days", value: $account.lookbackDays, in: 1...90
        )
        Toggle(
          "I authorize this account's read-only connection test. Synchronization will remain On Demand unless I enable it.",
          isOn: $consent
        ).toggleStyle(.checkbox)
        Text("3. Test and connect").font(.headline)
        if email.busy { ProgressView("Waiting for authorization or encrypted connection test…") }
        if !email.message.isEmpty {
          Text(email.message).font(.system(size: 12)).textSelection(.enabled).foregroundStyle(
            email.message.hasPrefix("Connected") ? .green : .orange)
        }
        Button(
          provider.oauth ? "Sign in and test read-only access" : "Connect and test read-only access"
        ) {
          email.connect(account, password: password, clientSecret: clientSecret)
          password = ""
          clientSecret = ""
        }.buttonStyle(.borderedProminent).disabled(!valid || email.busy || email.storageLocked)
        Text(
          "Passwords and tokens never appear in command arguments, logs or configuration files. ApplySpace cannot send or modify mail. You can disconnect and remove local credentials at any time."
        ).font(.system(size: 11)).foregroundStyle(Theme.muted)
      }.padding(24)
    }.frame(minWidth: 600, idealWidth: 660, minHeight: 480, idealHeight: 720).background(
      Theme.background
    ).onAppear {
      if let existing { account = existing }
      configureOAuth = provider.oauth && account.clientId.isEmpty
      email.message = ""
    }.onDisappear {
      password = ""
      clientSecret = ""
    }.onChange(of: email.revision) {
      if email.state.accounts.contains(where: { $0.id == account.id && $0.authorized }) {
        dismiss()
      }
    }
  }
}

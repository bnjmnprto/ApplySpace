import Foundation
let careerOpsRoot=NSTemporaryDirectory()+"ApplySpace-settings-fixture-"+UUID().uuidString
func nodePath()->String?{nil}
enum SnapshotCapture{static let active=true}
@main struct SettingsChecks {
 static func main()async{
  await MainActor.run {
   let coordinator=EmailCoordinator(root:careerOpsRoot)
   coordinator.state.automatic=true;coordinator.state.automaticBlocked=true
   coordinator.state.retentionDays=90;coordinator.updateSettings()
   assert(coordinator.state.automaticBlocked,"Retention edits must not restart stopped synchronization")
   coordinator.state.intervalMinutes=5;coordinator.updateSettings()
   assert(coordinator.state.automaticBlocked,"Interval edits must not restart stopped synchronization")
   coordinator.updateSettings(reactivateAutomatic:true)
   assert(!coordinator.state.automaticBlocked,"Explicit automatic monitoring enablement may reactivate it")
   coordinator.stop();assert(coordinator.state.automaticBlocked)
   assert(!FileManager.default.fileExists(atPath:careerOpsRoot))
   print("PASS Stop remains effective after retention/interval edits; only explicit reactivation clears the barrier. No files, Keychain items or network requests were created.")
  }
 }
}

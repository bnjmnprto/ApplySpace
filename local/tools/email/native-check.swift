import Foundation
import Darwin
@main struct NativeChecks {
 static func main() async throws {
  let root=NSTemporaryDirectory()+"ApplySpace-email-check-"+UUID().uuidString
  try FileManager.default.createDirectory(atPath:root,withIntermediateDirectories:true)
  defer{try? FileManager.default.removeItem(atPath:root);try? MailKeychain.remove("a",root:root);try? MailKeychain.remove("b",root:root)}
  try MailKeychain.put(Data("fixture-one".utf8),account:"a",root:root)
  try MailKeychain.put(Data("fixture-two".utf8),account:"b",root:root)
  let a=try MailKeychain.get("a",root:root);assert(a==Data("fixture-one".utf8))
  let b=try MailKeychain.get("b",root:root);assert(b==Data("fixture-two".utf8))
  assert(MailKeychain.service(root) != MailKeychain.service(root+"demo"))
  try MailKeychain.remove("a",root:root)
  do{_ = try MailKeychain.get("a",root:root);fatalError("Removed credential remained accessible")}catch{}
  print("PASS Keychain account isolation, deletion and workspace namespace")
  let runner=MailProcessRunner(),start=Date()
  let task=Task{try await runner.run(executable:"/bin/sleep",args:["30"],input:Data(),root:root,timeout:35)}
  try await Task.sleep(nanoseconds:250_000_000);task.cancel()
  let value=try await task.value;assert(value.code != 0);assert(Date().timeIntervalSince(start)<3)
  print("PASS underlying process cancellation in \(Date().timeIntervalSince(start)) seconds")
  let result=try await runner.run(executable:"/usr/bin/python3",args:["-c","import sys;sys.stderr.write('x'*1000000);sys.stdout.write('ok')"],input:Data(),root:root,timeout:5)
  assert(result.code==0);assert(String(data:result.output,encoding:.utf8)=="ok")
  print("PASS concurrent stderr drain prevents pipe deadlock")
 }
}

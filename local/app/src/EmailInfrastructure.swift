import AppKit
import CryptoKit
import Foundation
import Security

struct MailFailure: LocalizedError {
  var message: String
  var errorDescription: String? { message }
}

/// Account UUID + workspace namespace prevents credentials leaking between accounts or demo workspaces.
enum MailKeychain {
  static func service(_ root: String) -> String {
    "com.benjaminprieto.applyspace.email."
      + SHA256.hash(data: Data(root.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
  }
  static func put(_ data: Data, account: String, root: String) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service(root),
      kSecAttrAccount as String: account,
    ]
    let result = SecItemUpdate(
      query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if result == errSecItemNotFound {
      var add = query
      add[kSecValueData as String] = data
      add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else {
        throw MailFailure(
          message: "Keychain could not save credentials. Unlock your login Keychain and retry.")
      }
    } else if result != errSecSuccess {
      throw MailFailure(
        message: "Keychain access was denied. Authorize access in macOS Keychain and retry.")
    }
  }
  static func get(_ account: String, root: String) throws -> Data {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service(root),
      kSecAttrAccount as String: account, kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
      let data = result as? Data
    else {
      throw MailFailure(
        message: "Credentials are missing or Keychain access was denied. Reconnect this account.")
    }
    return data
  }
  static func remove(_ account: String, root: String) throws {
    let status = SecItemDelete(
      [
        kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service(root),
        kSecAttrAccount as String: account,
      ] as CFDictionary)
    if status != errSecSuccess && status != errSecItemNotFound {
      throw MailFailure(
        message:
          "Keychain could not remove this account's credentials. Retry after unlocking the login Keychain."
      )
    }
  }
}
struct MailProcessResult {
  var code: Int32
  var output: Data
}
final class MailProcessRunner: @unchecked Sendable {
  private let lock = NSLock()
  private var process: Process?
  private var cancelled = false
  func cancel() {
    lock.lock()
    cancelled = true
    let current = process
    lock.unlock()
    if let current, current.isRunning {
      current.terminate()
      DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
        if current.isRunning { Darwin.kill(current.processIdentifier, SIGKILL) }
      }
    }
  }
  private func resetCancellation() {
    lock.lock()
    cancelled = false
    lock.unlock()
  }
  func run(
    executable: String, args: [String], input: Data, root: String, timeout: Double = 180,
    onLine: (@Sendable (Data) -> Void)? = nil
  ) async throws -> MailProcessResult {
    resetCancellation()
    return try await withTaskCancellationHandler(
      operation: {
        try await withCheckedThrowingContinuation { continuation in
          DispatchQueue.global(qos: .userInitiated).async {
            let task = Process()
            let stdin = Pipe()
            let stdout = Pipe()
            let stderr = Pipe()
            task.executableURL = URL(fileURLWithPath: executable)
            task.arguments = args
            task.currentDirectoryURL = URL(fileURLWithPath: root)
            task.standardInput = stdin
            task.standardOutput = stdout
            task.standardError = stderr
            var environment = ProcessInfo.processInfo.environment
            environment["CAREER_OPS_ROOT"] = root
            environment["PYTHONUNBUFFERED"] = "1"
            if let runtime = Bundle.main.resourceURL?.appendingPathComponent("Runtime") {
              let python = runtime.appendingPathComponent("python/bin/python3").path
              if FileManager.default.isExecutableFile(atPath: python) {
                environment["APPLYSPACE_PYTHON"] = python
              }
              environment["PATH"] = runtime.path + ":" + (environment["PATH"] ?? "/usr/bin:/bin")
            }
            task.environment = environment
            self.lock.lock()
            self.process = task
            self.lock.unlock()
            do {
              try task.run()
              self.lock.lock()
              let cancelled = self.cancelled
              self.lock.unlock()
              if cancelled {
                task.terminate()
                try stdin.fileHandleForWriting.close()
              } else {
                try stdin.fileHandleForWriting.write(contentsOf: input)
                try stdin.fileHandleForWriting.close()
              }
            } catch {
              self.lock.lock()
              self.process = nil
              self.lock.unlock()
              continuation.resume(
                throwing: MailFailure(
                  message: "Email helper could not start. Check application dependencies and retry."
                ))
              return
            }
            let deadline = DispatchWorkItem {
              if task.isRunning {
                task.terminate()
                DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                  if task.isRunning { Darwin.kill(task.processIdentifier, SIGKILL) }
                }
              }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
            // Drain stderr concurrently so an error cannot deadlock the helper. Never log raw provider output.
            let drain = DispatchGroup()
            drain.enter()
            DispatchQueue.global().async {
              _ = stderr.fileHandleForReading.readDataToEndOfFile()
              drain.leave()
            }
            var output = Data()
            var pending = Data()
            while true {
              let part = stdout.fileHandleForReading.availableData
              if part.isEmpty { break }
              if output.count + part.count > 20 * 1024 * 1024 {
                self.cancel()
                break
              }
              output.append(part)
              pending.append(part)
              while let end = pending.firstIndex(of: 10) {
                let line = pending[..<end]
                onLine?(Data(line))
                pending.removeSubrange(...end)
              }
            }
            task.waitUntilExit()
            drain.wait()
            deadline.cancel()
            self.lock.lock()
            self.process = nil
            self.lock.unlock()
            continuation.resume(
              returning: MailProcessResult(code: task.terminationStatus, output: output))
          }
        }
      }, onCancel: { self.cancel() })
  }
}

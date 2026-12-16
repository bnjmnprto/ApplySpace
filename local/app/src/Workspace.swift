import Foundation

enum ApplySpaceWorkspace {
  static func demoNodeOptions(root: String) -> String {
    let path = (root + "/local/tools/demo-network-fence.mjs").replacingOccurrences(
      of: "\\", with: "\\\\"
    ).replacingOccurrences(of: "\"", with: "\\\"")
    return "--import=\"" + path + "\""
  }
  static let demo =
    CommandLine.arguments.contains("--demo")
    || Bundle.main.object(forInfoDictionaryKey: "ApplySpaceDemo") as? Bool == true
  static let portable =
    Bundle.main.object(forInfoDictionaryKey: "ApplySpacePortable") as? Bool == true
  static let root: String = {
    let args = CommandLine.arguments
    let explicit =
      args.firstIndex(of: "--workspace").flatMap {
        args.indices.contains($0 + 1) ? args[$0 + 1] : nil
      } ?? ProcessInfo.processInfo.environment["APPLYSPACE_WORKSPACE"]
    var path =
      explicit
      ?? ((portable || demo)
        ? NSHomeDirectory() + "/Library/Application Support/ApplySpace/Workspaces/"
          + (demo ? "Demo" : "Default") : NSHomeDirectory() + "/applyspace")
    if demo && FileManager.default.fileExists(atPath: path) {
      let marker = URL(fileURLWithPath: path + "/local/workspace.json")
      let raw = try? Data(contentsOf: marker)
      let value = raw.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
      if value?["demo"] as? Bool != true {
        path =
          NSHomeDirectory() + "/Library/Application Support/ApplySpace/Workspaces/Isolated-Demo-"
          + UUID().uuidString
      }
    }
    // Personal workspaces are never initialized, overwritten or migrated by a packaged build.
    if portable || demo, let source = Bundle.main.resourceURL?.appendingPathComponent("Engine"),
      FileManager.default.fileExists(atPath: source.path),
      !FileManager.default.fileExists(atPath: path)
    {
      do {
        try FileManager.default.createDirectory(
          atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true,
          attributes: [.posixPermissions: 0o700])
        try FileManager.default.copyItem(at: source, to: URL(fileURLWithPath: path))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path)
        let snapshot = URL(fileURLWithPath: path + "/local/app/data.json")
        if let data = try? Data(contentsOf: snapshot),
          let text = String(data: data, encoding: .utf8),
          let encoded = String(data: try JSONEncoder().encode(path), encoding: .utf8)
        {
          let escaped = String(encoded.dropFirst().dropLast())
          try Data(text.replacingOccurrences(of: "__APPLYSPACE_WORKSPACE__", with: escaped).utf8)
            .write(to: snapshot, options: .atomic)
        }
      } catch { /* Native dependency/recovery interface reports missing initialization. */  }
    }
    return path
  }()
  static var needsSetup: Bool {
    !FileManager.default.fileExists(atPath: root + "/local/app/onboarding-complete.json")
      && (portable || !FileManager.default.fileExists(atPath: root + "/cv.md"))
  }
  static let shared =
    UserDefaults(
      suiteName: "com.benjaminprieto.applyspace."
        + (demo ? "demo.shared" : portable ? "beta.shared" : "shared")) ?? .standard
}

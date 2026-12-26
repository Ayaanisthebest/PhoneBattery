import Foundation

/// "Start at login" is a LaunchAgent file; removing the file turns it off.
enum LoginItem {
  private static let url = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/LaunchAgents/\(bundleID).plist")

  static var isEnabled: Bool { FileManager.default.fileExists(atPath: url.path) }

  static func set(_ enabled: Bool) {
    do {
      guard enabled else { return try FileManager.default.removeItem(at: url) }
      let agent: [String: Any] = [
        "Label": bundleID,
        "ProgramArguments": [Bundle.main.executablePath!, "--background"],
        "RunAtLoad": true,
        "KeepAlive": ["SuccessfulExit": false],
        "LimitLoadToSessionType": "Aqua",
      ]
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try PropertyListSerialization.data(fromPropertyList: agent, format: .xml, options: 0).write(to: url)
    } catch {
      log.error("login item: \(error.localizedDescription, privacy: .public)")
    }
  }
}

import Foundation
import notify
import WidgetKit

/// Redraws the Battery Rings widget when any battery it shows changes.
final class WidgetUpdater {
  private let events = ["com.apple.system.powersources.percent", "com.apple.system.powersources.source",
                        "com.apple.system.accpowersources.timeremaining", "com.apple.system.accpowersources.source",
                        "com.apple.system.accpowersources.attach"]
  private var shown: [Battery] = []
  private var scheduled = false

  func start() {
    for event in events {
      var token: Int32 = 0
      notify_register_dispatch(event, &token, .main) { [weak self] _ in self?.schedule() }
    }
    schedule()
  }

  /// Several events usually arrive together, so they are handled as one.
  private func schedule() {
    guard !scheduled else { return }
    scheduled = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
      guard let self else { return }
      scheduled = false
      let now = Battery.all()
      guard now != shown else { return }
      shown = now
      WidgetCenter.shared.reloadTimelines(ofKind: "PhoneBatteryRings")
      log.info("widget: \(now.count) batteries")
    }
  }
}

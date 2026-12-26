import AppKit
import os
import SwiftUI

let bundleID = "io.github.ayaanisthebest.PhoneBattery"  // Bundle.main is not the app when run through the command link
let log = Logger(subsystem: bundleID, category: "main")
let showWindow = Notification.Name("\(bundleID).showWindow")
let refreshRequest = Notification.Name("\(bundleID).refresh")

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private let monitor = Monitor()
  private let widgetUpdater = WidgetUpdater()
  private var window: NSWindow?
  private var terminate: DispatchSourceSignal?

  func applicationDidFinishLaunching(_ notification: Notification) {
    if LoginItem.isEnabled { LoginItem.set(true) }  // keeps the path right if the app was moved
    DistributedNotificationCenter.default().addObserver(self, selector: #selector(openWindow), name: showWindow, object: nil)
    DistributedNotificationCenter.default().addObserver(self, selector: #selector(refresh), name: refreshRequest, object: nil)
    signal(SIGTERM, SIG_IGN)
    terminate = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
    terminate?.setEventHandler { NSApp.terminate(nil) }
    terminate?.resume()
    monitor.start()
    widgetUpdater.start()
    if !CommandLine.arguments.contains("--background") { openWindow() }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    openWindow()
    return false
  }

  func applicationWillTerminate(_ notification: Notification) { monitor.stop() }

  @objc private func refresh() { monitor.refresh() }

  @objc private func openWindow() {
    if window == nil {
      let view = NSHostingController(rootView: SettingsView(monitor: monitor))
      window = NSWindow(contentViewController: view)
      window?.title = "PhoneBattery"
      window?.styleMask = [.titled, .closable, .miniaturizable]
      window?.isReleasedWhenClosed = false
      window?.delegate = self
      window?.center()
    }
    NSApp.setActivationPolicy(.regular)
    window?.makeKeyAndOrderFront(nil)
    NSApp.activate()
  }

  func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }
}

func makeMenu() -> NSMenu {
  let app = NSMenu()
  app.addItem(withTitle: "About PhoneBattery", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
  app.addItem(.separator())
  app.addItem(withTitle: "Quit PhoneBattery", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
  let window = NSMenu(title: "Window")
  window.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
  let bar = NSMenu()
  for menu in [app, window] {
    let item = NSMenuItem()
    item.submenu = menu
    bar.addItem(item)
  }
  return bar
}

CLI.runIfNeeded()

// A second copy would list the phone twice, so it asks the running one to show its window and quits.
if !AppLock.take() {
  if !CommandLine.arguments.contains("--background") {
    DistributedNotificationCenter.default().postNotificationName(showWindow, object: nil, deliverImmediately: true)
  }
  exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.mainMenu = makeMenu()
app.setActivationPolicy(.accessory)
app.run()

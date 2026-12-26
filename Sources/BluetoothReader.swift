import CoreBluetooth
import Foundation

/// Reads the standard Bluetooth battery level from one iPhone, matched by name. Never connects to anything else.
final class BluetoothReader: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
  private let batteryService = CBUUID(string: "180F")
  private let batteryLevel = CBUUID(string: "2A19")
  private let savedID = "bluetoothID"
  private let timeout: TimeInterval = 25
  private var central: CBCentralManager?
  private var peripheral: CBPeripheral?
  private var phoneName = ""
  private var attempt = 0
  var onReading: (Int) -> Void = { _ in }

  func forgetPhone() {
    finish()
    UserDefaults.standard.removeObject(forKey: savedID)
  }

  func read(phoneNamed name: String) {
    phoneName = name
    // Created on first use, so macOS only asks for Bluetooth access once it is needed.
    guard let central else {
      central = CBCentralManager(delegate: self, queue: .main)
      return
    }
    guard central.state == .poweredOn else { return }
    finish()
    attempt += 1
    let current = attempt
    if let saved = UserDefaults.standard.string(forKey: savedID).flatMap(UUID.init),
       let known = central.retrievePeripherals(withIdentifiers: [saved]).first {
      connect(known)
    } else {
      central.scanForPeripherals(withServices: nil)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
      guard let self, self.attempt == current, self.peripheral != nil || central.isScanning else { return }
      log.info("bluetooth: no answer")
      self.finish()
    }
  }

  private func connect(_ found: CBPeripheral) {
    central?.stopScan()
    peripheral = found
    found.delegate = self
    central?.connect(found)
  }

  private func finish() {
    guard let central, central.state == .poweredOn else { return }
    central.stopScan()
    if let peripheral { central.cancelPeripheralConnection(peripheral) }
    peripheral = nil
  }

  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    if central.state == .poweredOn { read(phoneNamed: phoneName) }
  }

  func centralManager(_ central: CBCentralManager, didDiscover found: CBPeripheral,
                      advertisementData: [String: Any], rssi: NSNumber) {
    if peripheral == nil, found.name == phoneName { connect(found) }
  }

  func centralManager(_ central: CBCentralManager, didConnect connected: CBPeripheral) {
    connected.discoverServices([batteryService])
  }

  func centralManager(_ central: CBCentralManager, didFailToConnect failed: CBPeripheral, error: Error?) {
    finish()
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
    guard let service = peripheral.services?.first(where: { $0.uuid == batteryService }) else { return finish() }
    peripheral.discoverCharacteristics([batteryLevel], for: service)
  }

  func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
    guard let level = service.characteristics?.first(where: { $0.uuid == batteryLevel }) else { return finish() }
    peripheral.readValue(for: level)
  }

  func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
    if let percent = characteristic.value?.first, percent <= 100 {
      UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: savedID)
      onReading(Int(percent))
    }
    finish()
  }
}

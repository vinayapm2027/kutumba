import Flutter
import UIKit
import CryptoKit
import Security

private enum ProtectionError: Error { case unavailable }

private func deviceKey(create: Bool) throws -> SymmetricKey {
  let item: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "kutumba.trial.v2",
    kSecAttrAccount as String: "local-inventory"
  ]
  var query = item
  query[kSecReturnData as String] = true
  var result: CFTypeRef?
  let status = SecItemCopyMatching(query as CFDictionary, &result)
  if status == errSecSuccess, let bytes = result as? Data, bytes.count == 32 {
    return SymmetricKey(data: bytes)
  }
  guard status == errSecItemNotFound, create else { throw ProtectionError.unavailable }
  let key = SymmetricKey(size: .bits256)
  var insert = item
  insert[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
  insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
  guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else {
    throw ProtectionError.unavailable
  }
  return key
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "kutumba/trial", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { call, result in
      if call.method == "seal" || call.method == "open" {
        do {
          guard let input = call.arguments as? FlutterStandardTypedData else {
            throw ProtectionError.unavailable
          }
          let key = try deviceKey(create: call.method == "seal")
          let data: Data
          if call.method == "seal" {
            guard let combined = try AES.GCM.seal(input.data, using: key).combined else {
              throw ProtectionError.unavailable
            }
            data = combined
          } else {
            let box = try AES.GCM.SealedBox(combined: input.data)
            data = try AES.GCM.open(box, using: key)
          }
          result(FlutterStandardTypedData(bytes: data))
        } catch {
          result(FlutterError(code: "storage", message: "Device protection unavailable", details: nil))
        }
        return
      }
      // Only encrypted handoff files belong in Documents. The inventory
      // and local receipts stay under private Application Support.
      if call.method == "backupFolder" {
        do {
          let folder = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
          var url = folder.appendingPathComponent("Backups", isDirectory: true)
          try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try url.setResourceValues(values)
          result(url.path)
        } catch {
          result(FlutterError(code: "file", message: "Backups folder unavailable", details: nil))
        }
        return
      }
      guard call.method == "directory" else {
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        let fm = FileManager.default
        var url = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                             appropriateFor: nil, create: true)
          .appendingPathComponent("Trial", isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        result(url.path)
      } catch {
        result(FlutterError(code: "storage", message: "Local storage unavailable", details: nil))
      }
    }
  }
}

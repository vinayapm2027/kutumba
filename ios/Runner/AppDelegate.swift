import Flutter
import UIKit
import CryptoKit
import Security
import PhotosUI
import Photos
import Vision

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
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PHPickerViewControllerDelegate {
  private var pendingImage: FlutterResult?

  private func finish(_ value: Any?) {
    let callback = pendingImage
    pendingImage = nil
    callback?(value)
  }

  private func chooseScreenshot(_ result: @escaping FlutterResult) {
    guard pendingImage == nil else {
      result(FlutterError(code: "busy", message: "Choose one image.", details: nil))
      return
    }
    pendingImage = result
    PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
      DispatchQueue.main.async {
        guard status == .authorized || status == .limited else {
          self.finish(FlutterError(code: "permission", message: "Allow selected photos.", details: nil))
          return
        }
        guard let presenter = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene })
          .flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController,
          presenter.presentedViewController == nil else {
          self.finish(FlutterError(code: "busy", message: "Try again.", details: nil))
          return
        }
        var config = PHPickerConfiguration(photoLibrary: PHPhotoLibrary.shared())
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        picker.isModalInPresentation = true
        presenter.present(picker, animated: true)
      }
    }
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated: true)
    guard let selection = results.first else { finish(nil); return }
    // Never load the item provider. Only an authorized, on-device asset can be read.
    guard let id = selection.assetIdentifier,
          let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject,
          asset.pixelWidth * asset.pixelHeight <= 12000000 else {
      finish(FlutterError(code: "local", message: "Select an allowed local screenshot.", details: nil))
      return
    }
    let options = PHImageRequestOptions()
    options.isNetworkAccessAllowed = false
    options.deliveryMode = .highQualityFormat
    options.version = .current
    PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
      DispatchQueue.main.async {
        guard let data = data, data.count <= 12000000 else {
          self.finish(FlutterError(code: "local", message: "Local image unavailable.", details: nil))
          return
        }
        self.finish(FlutterStandardTypedData(bytes: data))
      }
    }
  }

  private func recognize(_ input: Data, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(data: input, options: [:]).perform([request])
        let rows = (request.results ?? []).compactMap { $0.topCandidates(1).first }
        let text = rows.map { $0.string }.joined(separator: "\n")
        let confidence = rows.map { Int($0.confidence * 100) }.min() ?? 0
        DispatchQueue.main.async { result(["text": String(text.prefix(16000)), "confidence": confidence]) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "recognition", message: "Could not read this crop.", details: nil))
        }
      }
    }
  }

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
      if call.method == "chooseScreenshot" {
        self.chooseScreenshot(result)
        return
      }
      if call.method == "readScreenshot", let crop = call.arguments as? FlutterStandardTypedData {
        self.recognize(crop.data, result: result)
        return
      }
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

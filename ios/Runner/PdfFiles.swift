import Flutter
import QuickLook
import UIKit

/// Shows a PDF in the phone's own viewer, or saves a copy where the user
/// chooses. The app's own copy is deleted when either screen closes.
final class PdfFiles: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate,
  UIDocumentPickerDelegate
{
  private static let shared = PdfFiles()
  private let folder = FileManager.default.temporaryDirectory
    .appendingPathComponent("sample-mc", isDirectory: true)
  private var file: URL?
  private var saved: FlutterResult?

  static func register(with registrar: FlutterPluginRegistrar) {
    FlutterMethodChannel(name: "telequeue/pdf", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { call, result in shared.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    guard let arguments = call.arguments as? [String: Any],
      let name = arguments["name"] as? String,
      let bytes = arguments["bytes"] as? FlutterStandardTypedData,
      let page = topPage()
    else {
      result(FlutterError(code: "unavailable", message: nil, details: nil))
      return
    }
    do {
      deleteFile()
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let url = folder.appendingPathComponent((name as NSString).lastPathComponent)
      try bytes.data.write(to: url, options: .completeFileProtection)
      file = url
    } catch {
      result(FlutterError(code: "write-failed", message: nil, details: nil))
      return
    }
    switch call.method {
    case "view":
      let preview = QLPreviewController()
      preview.dataSource = self
      preview.delegate = self
      page.present(preview, animated: true)
      result(nil)
    case "save":
      finishSaving(false)
      saved = result
      let picker = UIDocumentPickerViewController(forExporting: [file!], asCopy: true)
      picker.delegate = self
      page.present(picker, animated: true)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func topPage() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var page = windows.first { $0.isKeyWindow }?.rootViewController
    while let next = page?.presentedViewController { page = next }
    return page
  }

  private func deleteFile() {
    try? FileManager.default.removeItem(at: folder)
    file = nil
  }

  private func finishSaving(_ isSaved: Bool) {
    saved?(isSaved)
    saved = nil
  }

  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { file == nil ? 0 : 1 }

  func previewController(_ controller: QLPreviewController, previewItemAt index: Int)
    -> QLPreviewItem
  {
    file! as NSURL
  }

  func previewControllerDidDismiss(_ controller: QLPreviewController) { deleteFile() }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL])
  {
    deleteFile()
    finishSaving(true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    deleteFile()
    finishSaving(false)
  }
}

import Flutter
import UIKit
import PhotosUI
import Speech
import AVFoundation

class SceneDelegate: FlutterSceneDelegate, PHPickerViewControllerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
  private var channel: FlutterMethodChannel?
  private var pending: FlutterResult?
  private var facility: String?
  private var recognition: SFSpeechRecognitionTask?
  private var recognizer: SFSpeechRecognizer?
  private let audio = AVAudioEngine()
  private var voiceID: UUID?

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    facility = connectionOptions.urlContexts.first.flatMap { facilityID($0.url) }
    if let route = connectionOptions.notificationResponse?.notification.request.content.userInfo["route"] as? String,
       route == "blood" || route.hasPrefix("AG-") {
      facility = route
    }
    NotificationCenter.default.addObserver(self, selector: #selector(openPush(_:)),
      name: Notification.Name("GaonPushTap"), object: nil)
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    guard let controller = window?.rootViewController as? FlutterViewController else { return }
    let bridge = FlutterMethodChannel(name: "gaon/device", binaryMessenger: controller.binaryMessenger)
    channel = bridge
    bridge.setMethodCallHandler { [weak self, weak controller] call, result in
      guard let self, let controller else { result(FlutterMethodNotImplemented); return }
      switch call.method {
      case "followIssues":
        if let topics = call.arguments as? [String] {
          (UIApplication.shared.delegate as? AppDelegate)?.followIssues(topics)
        }
        result(nil)
      case "bloodPush":
        guard let config = call.arguments as? [String:String],
              let app = UIApplication.shared.delegate as? AppDelegate else { result(false); return }
        result(app.enableBloodPush(config))
      case "directory":
        do {
          var dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                appropriateFor: nil, create: true)
          var values = URLResourceValues()
          values.isExcludedFromBackup = true
          try dir.setResourceValues(values)
          result(dir.path)
        } catch { result(FlutterError(code:"storage", message:"Storage unavailable", details:nil)) }
      case "facility":
        result(self.facility)
        self.facility = nil
      case "saveImage", "shareImage", "printImage":
        guard let bytes = call.arguments as? FlutterStandardTypedData, let image = UIImage(data:bytes.data) else {
          result(FlutterError(code:"image",message:"Image unavailable",details:nil));return
        }
        let anchor = CGRect(x:controller.view.bounds.midX,y:controller.view.bounds.midY,width:1,height:1)
        if call.method == "printImage" {
          let printer = UIPrintInteractionController.shared
          printer.printingItem = image
          printer.present(from:anchor,in:controller.view,animated:true,completionHandler:nil)
        } else if call.method == "saveImage" {
          let url = FileManager.default.temporaryDirectory.appendingPathComponent("sample-slip.png")
          do {
            try bytes.data.write(to:url,options:.atomic)
            controller.present(UIDocumentPickerViewController(forExporting:[url],asCopy:true),animated:true)
          } catch {result(FlutterError(code:"save",message:"Cannot save",details:nil));return}
        } else {
          let share = UIActivityViewController(activityItems:[image],applicationActivities:nil)
          share.popoverPresentationController?.sourceView=controller.view
          share.popoverPresentationController?.sourceRect=anchor
          controller.present(share,animated:true)
        }
        result(nil)
      case "share":
        guard let text = call.arguments as? String else { result(nil); return }
        let share = UIActivityViewController(activityItems:[text], applicationActivities:nil)
        share.popoverPresentationController?.sourceView = controller.view
        share.popoverPresentationController?.sourceRect = CGRect(x:controller.view.bounds.midX,y:controller.view.bounds.midY,width:1,height:1)
        controller.present(share,animated:true)
        result(nil)
      case "dial":
        if let digits = call.arguments as? String, digits.range(of:"^[+]?[0-9]{3,15}$",options:.regularExpression) != nil, let url=URL(string:"tel:"+digits) {
          UIApplication.shared.open(url)
        }
        result(nil)
      case "camera", "photo", "voice":
        guard self.pending == nil else { result(nil); return }
        self.pending = result
        if call.method == "camera" {
          guard UIImagePickerController.isSourceTypeAvailable(.camera) else { self.finish(FlutterError(code:"camera",message:"Camera unavailable",details:nil)); return }
          let picker = UIImagePickerController()
          picker.sourceType = .camera
          picker.delegate = self
          controller.present(picker,animated:true)
        } else if call.method == "photo" {
          var options = PHPickerConfiguration()
          options.filter = .images
          options.selectionLimit = 1
          let picker = PHPickerViewController(configuration: options)
          picker.delegate = self
          picker.isModalInPresentation = true
          controller.present(picker, animated: true)
        } else {
          self.dictate(call.arguments as? String ?? "en-IN")
        }
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  @objc private func openPush(_ notification: Notification) {
    channel?.invokeMethod("facility", arguments: notification.object)
  }

  private func facilityID(_ url: URL) -> String? {
    guard url.scheme == "aapnogaon", url.host == "facility" else { return nil }
    return url.lastPathComponent
  }

  override func scene(_ scene: UIScene, openURLContexts urls: Set<UIOpenURLContext>) {
    if let url = urls.first?.url, let id = facilityID(url) {
      channel?.invokeMethod("facility", arguments:id)
    } else { super.scene(scene, openURLContexts:urls) }
  }

  private func finish(_ value: Any?) {
    let result = pending
    pending = nil
    result?(value)
  }

  func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
    picker.dismiss(animated:true)
    guard let provider = results.first?.itemProvider else { finish(nil); return }
    provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
      guard let image = object as? UIImage else {
        DispatchQueue.main.async { self?.finish(nil) }
        return
      }
      self?.compress(image)
    }
  }
  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated:true)
    finish(nil)
  }
  func imagePickerController(_ picker: UIImagePickerController,didFinishPickingMediaWithInfo info:[UIImagePickerController.InfoKey:Any]){
    picker.dismiss(animated:true)
    guard let image = info[.originalImage] as? UIImage else { finish(nil);return }
    compress(image)
  }
  private func compress(_ image:UIImage){
      let scale = min(1, 960 / max(image.size.width, image.size.height))
      let size = CGSize(width:image.size.width * scale, height:image.size.height * scale)
      let format = UIGraphicsImageRendererFormat()
      format.scale = 1
      let resized = UIGraphicsImageRenderer(size:size, format:format).image { _ in
        image.draw(in:CGRect(origin:.zero, size:size))
      }
      var data = resized.jpegData(compressionQuality:0.72)
      if (data?.count ?? 0) > 360000 { data = resized.jpegData(compressionQuality:0.45) }
      let output = data.map { FlutterStandardTypedData(bytes:$0) }
      DispatchQueue.main.async { self.finish(output) }
  }

  private func dictate(_ locale: String) {
    SFSpeechRecognizer.requestAuthorization { [weak self] status in
      DispatchQueue.main.async {
        guard let self else { return }
        guard status == .authorized else { self.unavailable(); return }
        AVAudioSession.sharedInstance().requestRecordPermission { allowed in
          DispatchQueue.main.async {
            if allowed { self.startVoice(locale) } else { self.unavailable() }
          }
        }
      }
    }
  }

  private func unavailable() {
    finish(FlutterError(code:"voice",message:"Speech unavailable",details:nil))
  }

  private func startVoice(_ locale: String) {
    guard let speech = SFSpeechRecognizer(locale:Locale(identifier:locale)), speech.isAvailable else {
      unavailable()
      return
    }
    recognizer = speech
    let id = UUID()
    voiceID = id
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.shouldReportPartialResults = true
    var last = ""
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.record, mode:.measurement)
      try session.setActive(true)
      let input = audio.inputNode
      let format = input.outputFormat(forBus:0)
      guard format.sampleRate > 0, format.channelCount > 0 else { stopVoice(id,""); return }
      input.installTap(onBus:0, bufferSize:1024, format:format) { buffer, _ in request.append(buffer) }
      audio.prepare()
      try audio.start()
      recognition = speech.recognitionTask(with:request) { [weak self] partial, error in
        DispatchQueue.main.async {
          if let partial { last = partial.bestTranscription.formattedString }
          if error != nil || partial?.isFinal == true { self?.stopVoice(id,last) }
        }
      }
      DispatchQueue.main.asyncAfter(deadline:.now()+10) { [weak self] in self?.stopVoice(id,last) }
    } catch { stopVoice(id,"") }
  }

  private func stopVoice(_ id: UUID, _ text: String) {
    guard voiceID == id else { return }
    voiceID = nil
    audio.stop()
    audio.inputNode.removeTap(onBus:0)
    recognition?.cancel()
    recognition = nil
    recognizer = nil
    try? AVAudioSession.sharedInstance().setActive(false)
    if text.isEmpty { unavailable() } else { finish(text) }
  }
}

import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private let mediaChannelName = "com.tripthrd.media"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    registerMediaChannel()
    return launched
  }

  private func registerMediaChannel() {
    guard let registrar = registrar(forPlugin: "TripThrdMedia") else {
      return
    }

    let channel = FlutterMethodChannel(
      name: mediaChannelName,
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "convertHeicToJpeg" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.convertHeicToJpeg(call: call, result: result)
    }
  }

  private func convertHeicToJpeg(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard
      let args = call.arguments as? [String: Any],
      let path = args["path"] as? String
    else {
      result(
        FlutterError(
          code: "bad_args",
          message: "A source image path is required.",
          details: nil
        )
      )
      return
    }

    let quality = (args["quality"] as? NSNumber)?.doubleValue ?? 0.85
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let outputPath = try Self.writeJpeg(from: path, quality: CGFloat(quality))
        DispatchQueue.main.async {
          result(outputPath)
        }
      } catch {
        DispatchQueue.main.async {
          result(
            FlutterError(
              code: "convert_failed",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      }
    }
  }

  private static func writeJpeg(from path: String, quality: CGFloat) throws -> String {
    let sourceUrl = URL(fileURLWithPath: path)
    let data = try Data(contentsOf: sourceUrl)
    guard let image = UIImage(data: data) else {
      throw NSError(
        domain: "com.tripthrd.media",
        code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Could not decode the selected photo."]
      )
    }

    let scaled = scaleIfNeeded(image, maxSide: 1920)
    guard let jpeg = scaled.jpegData(compressionQuality: min(max(quality, 0.1), 1.0)) else {
      throw NSError(
        domain: "com.tripthrd.media",
        code: 2,
        userInfo: [NSLocalizedDescriptionKey: "Could not convert the photo to JPEG."]
      )
    }

    let outputUrl = FileManager.default.temporaryDirectory
      .appendingPathComponent("tripthrd_\(UUID().uuidString).jpg")
    try jpeg.write(to: outputUrl, options: .atomic)
    return outputUrl.path
  }

  private static func scaleIfNeeded(_ image: UIImage, maxSide: CGFloat) -> UIImage {
    let size = image.size
    let longest = max(size.width, size.height)
    guard longest > maxSide, longest > 0 else { return image }

    let scale = maxSide / longest
    let target = CGSize(width: size.width * scale, height: size.height * scale)
    let renderer = UIGraphicsImageRenderer(size: target)
    return renderer.image { _ in
      image.draw(in: CGRect(origin: .zero, size: target))
    }
  }
}

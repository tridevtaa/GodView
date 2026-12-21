import CoreImage
import Flutter
import UIKit
import Vision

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "Cutout") {
      Cutout.register(registrar.messenger())
    }
  }
}

// Cuts the school's building out of its hero still for the home screen
// widgets (lib/data/widget_sync.dart). iOS 17 and later; nil otherwise.
enum Cutout {
    static func register(_ messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "in.godview.app/cutout", binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            guard call.method == "cut", let data = (call.arguments as? FlutterStandardTypedData)?.data else {
                return result(FlutterMethodNotImplemented)
            }
            DispatchQueue.global(qos: .utility).async {
                let png = cut(data)
                DispatchQueue.main.async { result(png.map { FlutterStandardTypedData(bytes: $0) }) }
            }
        }
    }

    static func cut(_ data: Data) -> Data? {
        guard #available(iOS 17.0, *), var image = CIImage(data: data) else { return nil }
        let longest = max(image.extent.width, image.extent.height)
        if longest > 1024 {
            let s = 1024 / longest
            image = image.transformed(by: CGAffineTransform(scaleX: s, y: s))
        }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: image)
        guard (try? handler.perform([request])) != nil, let found = request.results?.first,
              let buffer = try? found.generateMaskedImage(ofInstances: found.allInstances, from: handler, croppedToInstancesExtent: true)
        else { return nil }
        let out = CIImage(cvPixelBuffer: buffer)
        guard let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg).pngData()
    }
}

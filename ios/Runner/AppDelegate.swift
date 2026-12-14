import CoreLocation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let deviceLocation = ForegroundDeviceLocation()
  private var locationChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "com.bloodonor.bloodonor/device_location",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [deviceLocation] call, result in
      guard call.method == "readCurrentLocation" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard UIApplication.shared.applicationState == .active else {
        result(FlutterError(code: "inactive", message: nil, details: nil))
        return
      }
      deviceLocation.read(result)
    }
    locationChannel = channel
  }
}

private final class ForegroundDeviceLocation: NSObject, CLLocationManagerDelegate {
  private var manager: CLLocationManager?
  private var reply: FlutterResult?
  private var timeout: DispatchWorkItem?
  private var permissionRequested = false
  private var locationRequested = false

  override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(didEnterBackground(_:)),
      name: UIScene.didEnterBackgroundNotification,
      object: nil
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  func read(_ result: @escaping FlutterResult) {
    guard reply == nil else {
      result(FlutterError(code: "busy", message: nil, details: nil))
      return
    }

    reply = result
    let manager = CLLocationManager()
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    self.manager = manager
    let timeout = DispatchWorkItem { [weak self] in
      self?.fail("location_timeout")
    }
    self.timeout = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: timeout)
    manager.delegate = self
    advance(manager)
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    advance(manager)
  }

  func locationManager(
    _ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus
  ) {
    if #available(iOS 14.0, *) { return }
    advance(manager)
  }

  private func advance(_ manager: CLLocationManager) {
    guard self.manager === manager else { return }
    let status: CLAuthorizationStatus
    if #available(iOS 14.0, *) {
      status = manager.authorizationStatus
    } else {
      status = CLLocationManager.authorizationStatus()
    }

    switch status {
    case .notDetermined:
      guard !permissionRequested else { return }
      permissionRequested = true
      manager.requestWhenInUseAuthorization()
    case .authorizedAlways, .authorizedWhenInUse:
      guard !locationRequested else { return }
      locationRequested = true
      manager.requestLocation()
    case .denied, .restricted:
      fail("permission_denied")
    @unknown default:
      fail("location_disabled")
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard self.manager === manager else { return }
    guard let fix = locations.last(where: {
      let age = Date().timeIntervalSince($0.timestamp)
      return $0.horizontalAccuracy >= 0 && (0...30).contains(age)
        && CLLocationCoordinate2DIsValid($0.coordinate)
    }) else {
      fail("location_unavailable")
      return
    }
    finish(["latitude": fix.coordinate.latitude, "longitude": fix.coordinate.longitude])
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    guard self.manager === manager else { return }
    fail((error as? CLError)?.code == .denied ? "permission_denied" : "location_unavailable")
  }

  @objc private func didEnterBackground(_ notification: Notification) {
    if reply != nil { fail("inactive") }
  }

  private func fail(_ code: String) {
    finish(FlutterError(code: code, message: nil, details: nil))
  }

  private func finish(_ value: Any) {
    let result = reply
    reply = nil
    timeout?.cancel()
    timeout = nil
    manager?.delegate = nil
    manager?.stopUpdatingLocation()
    manager = nil
    permissionRequested = false
    locationRequested = false
    result?(value)
  }
}

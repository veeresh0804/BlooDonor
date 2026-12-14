import '../errors/app_exception.dart';
import 'device_location_native.dart'
    if (dart.library.js_interop) 'browser_location_web.dart'
    as platform;

bool get canUseDeviceLocation => platform.canUseDeviceLocation;

Future<({double latitude, double longitude})> readDeviceLocation() async {
  final position = await platform.readDeviceLocation();
  if (!position.latitude.isFinite ||
      !position.longitude.isFinite ||
      position.latitude.abs() > 90 ||
      position.longitude.abs() > 180) {
    throw const LocationException('The device returned invalid coordinates.');
  }
  return position;
}

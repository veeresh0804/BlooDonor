import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../errors/app_exception.dart';

const _channel = MethodChannel('com.bloodonor.bloodonor/device_location');

bool get canUseDeviceLocation =>
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

Future<({double latitude, double longitude})> readDeviceLocation() async {
  if (!canUseDeviceLocation) {
    throw const LocationException('Device location is unavailable.');
  }
  try {
    final coordinates = await _channel
        .invokeMapMethod<String, num>('readCurrentLocation')
        .timeout(const Duration(seconds: 22));
    final latitude = coordinates?['latitude'];
    final longitude = coordinates?['longitude'];
    if (latitude == null || longitude == null) {
      throw const LocationException('The device returned no location.');
    }
    return (latitude: latitude.toDouble(), longitude: longitude.toDouble());
  } on PlatformException catch (error) {
    throw LocationException('Could not get device location.', code: error.code);
  }
}

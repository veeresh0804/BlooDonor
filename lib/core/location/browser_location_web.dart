import 'dart:async';
import 'dart:js_interop';

import '../errors/app_exception.dart';

@JS('isSecureContext')
external bool get _isSecureContext;

@JS('navigator.geolocation')
external _Geolocation? get _geolocation;

extension type _Geolocation(JSObject _) implements JSObject {
  external void getCurrentPosition(
    JSFunction success,
    JSFunction failure,
    _LocationOptions options,
  );
}

extension type _LocationOptions._(JSObject _) implements JSObject {
  external _LocationOptions({int timeout, bool enableHighAccuracy});
}

extension type _Position(JSObject _) implements JSObject {
  external _Coordinates get coords;
}

extension type _Coordinates(JSObject _) implements JSObject {
  external double get latitude;
  external double get longitude;
}

extension type _PositionError(JSObject _) implements JSObject {
  external int get code;
}

bool get canUseDeviceLocation => _isSecureContext && _geolocation != null;

Future<({double latitude, double longitude})> readDeviceLocation() async {
  final geolocation = _geolocation;
  if (!_isSecureContext || geolocation == null) {
    throw UnsupportedError('Device location is unavailable.');
  }

  final result = Completer<({double latitude, double longitude})>();
  geolocation.getCurrentPosition(
    ((_Position position) {
      result.complete((
        latitude: position.coords.latitude,
        longitude: position.coords.longitude,
      ));
    }).toJS,
    ((_PositionError error) {
      final code = switch (error.code) {
        1 => 'permission_denied',
        2 => 'location_disabled',
        _ => 'location_timeout',
      };
      result.completeError(
        LocationException('Could not get your location.', code: code),
      );
    }).toJS,
    _LocationOptions(timeout: 10000, enableHighAccuracy: false),
  );
  // A browser may wait on the user permission prompt before starting its
  // own timeout. The form still needs to return to a usable state.
  return result.future.timeout(const Duration(seconds: 20));
}

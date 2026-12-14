import 'dart:async';
import 'dart:js_interop';

@JS('navigator.onLine')
external bool get _isOnline;

@JS('window.addEventListener')
external void _addListener(String event, JSFunction callback);

@JS('window.removeEventListener')
external void _removeListener(String event, JSFunction callback);

bool? get browserIsOnline => _isOnline;

Stream<bool> get browserConnectionChanges {
  late final StreamController<bool> controller;
  final online = ((JSObject _) => controller.add(true)).toJS;
  final offline = ((JSObject _) => controller.add(false)).toJS;
  controller = StreamController<bool>(
    onListen: () {
      _addListener('online', online);
      _addListener('offline', offline);
    },
    onCancel: () {
      _removeListener('online', online);
      _removeListener('offline', offline);
    },
  );
  return controller.stream;
}

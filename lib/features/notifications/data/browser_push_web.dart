import 'dart:async';
import 'dart:collection';
import 'dart:js_interop';

import 'package:firebase_messaging/firebase_messaging.dart';

@JS('bloodonorWebPush')
external _PushBridge? get _bridge;

extension type _PushBridge(JSObject _) implements JSObject {
  external bool available();
  external JSFunction? get clearPendingRoutes;
  external String permission();
  external JSPromise<JSString> requestPermission();
  external JSPromise<JSAny?> exclusive(JSFunction action);
  external JSPromise<JSFunction> listen(
    _PublicOptions config,
    JSFunction receive,
  );
  external JSPromise<JSString> token(_PublicOptions config, String vapidKey);
}

extension type _PublicOptions._(JSObject _) implements JSObject {
  external _PublicOptions({
    required String apiKey,
    required String projectId,
    required String messagingSenderId,
    required String appId,
  });
}

class BrowserPush {
  static const _apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  static const _projectId = String.fromEnvironment('FIREBASE_WEB_PROJECT_ID');
  static const _senderId = String.fromEnvironment(
    'FIREBASE_WEB_MESSAGING_SENDER_ID',
  );
  static const _appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const _vapidKey = String.fromEnvironment(
    'FIREBASE_WEB_VAPID_PUBLIC_KEY',
  );

  final Queue<RemoteMessage> _pendingMessages = Queue<RemoteMessage>();
  late final StreamController<RemoteMessage> _messages =
      StreamController<RemoteMessage>.broadcast(onListen: _flushPending);
  JSFunction? _unsubscribe;
  int _listenGeneration = 0;
  bool _disposed = false;

  static bool get available =>
      RegExp(r'^AIza[A-Za-z0-9_-]{35}$').hasMatch(_apiKey) &&
      RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(_projectId) &&
      RegExp(r'^\d{6,20}$').hasMatch(_senderId) &&
      RegExp('^1:$_senderId:web:[0-9a-f]+\$').hasMatch(_appId) &&
      RegExp(r'^B[A-Za-z0-9_-]{86}=?$').hasMatch(_vapidKey) &&
      _bridge?.available() == true &&
      _bridge?.clearPendingRoutes != null;

  _PublicOptions get _options => _PublicOptions(
    apiKey: _apiKey,
    projectId: _projectId,
    messagingSenderId: _senderId,
    appId: _appId,
  );

  bool get granted => available && _bridge?.permission() == 'granted';
  Stream<RemoteMessage> get messages => _messages.stream;

  void _receive(String type, String requestId) {
    if (_disposed) return;
    final message = RemoteMessage(
      data: {'type': type, 'request_id': requestId},
    );
    if (_messages.hasListener) {
      _messages.add(message);
    } else if (_pendingMessages.length < 8) {
      _pendingMessages.addLast(message);
    }
  }

  void _flushPending() {
    while (_pendingMessages.isNotEmpty && !_disposed) {
      _messages.add(_pendingMessages.removeFirst());
    }
  }

  Future<bool> requestPermission() async {
    if (!available) return false;
    return (await _bridge!.requestPermission().toDart).toDart == 'granted';
  }

  Future<void> exclusive(Future<void> Function() action) async {
    await _bridge!.exclusive((() => action().toJS).toJS).toDart;
  }

  Future<void> listen() async {
    if (_disposed || _unsubscribe != null) return;
    final generation = ++_listenGeneration;
    final unsubscribe = await _bridge!
        .listen(
          _options,
          ((String type, String requestId) {
            if (generation == _listenGeneration) _receive(type, requestId);
          }).toJS,
        )
        .toDart;
    if (_disposed || generation != _listenGeneration) {
      unsubscribe.callAsFunction();
      return;
    }
    _unsubscribe = unsubscribe;
  }

  Future<String> token() async =>
      (await _bridge!.token(_options, _vapidKey).toDart).toDart;

  void stopListening() {
    _listenGeneration++;
    _unsubscribe?.callAsFunction();
    _unsubscribe = null;
  }

  void clearPendingRoutes() {
    _pendingMessages.clear();
    _bridge?.clearPendingRoutes?.callAsFunction();
  }

  void dispose() {
    _disposed = true;
    stopListening();
    _pendingMessages.clear();
    unawaited(_messages.close());
  }
}

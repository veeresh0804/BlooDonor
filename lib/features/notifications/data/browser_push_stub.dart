import 'package:firebase_messaging/firebase_messaging.dart';

class BrowserPush {
  static bool get available => false;

  bool get granted => false;
  Stream<RemoteMessage> get messages => const Stream.empty();
  void clearPendingRoutes() {}

  Future<bool> requestPermission() async => false;

  Future<void> exclusive(Future<void> Function() action) => action();

  Future<void> listen() async {}

  Future<String> token() async {
    throw UnsupportedError('Browser notifications are unavailable');
  }

  void stopListening() {}

  void dispose() {}
}

import 'package:firebase_messaging/firebase_messaging.dart';

/// Status izin notifikasi OS. Di Android < 13 selalu [granted].
enum PushPermission { granted, denied, notDetermined }

/// Pesan push yang tiba saat app di depan (Android tidak menampilkannya sendiri).
class PushMessage {
  const PushMessage({this.title, this.body, this.route});

  final String? title;
  final String? body;
  final String? route;
}

/// Pembungkus Firebase Messaging, dipisah supaya registrar dan layar bisa diuji tanpa Firebase.
abstract interface class PushClient {
  Future<String?> token();
  Stream<String> get tokenRefreshes;
  Future<PushPermission> permission();
  Future<PushPermission> requestPermission();

  /// `data.route` dari push yang membuka app dari keadaan mati (null bila bukan dari push).
  Future<String?> initialRoute();

  /// `data.route` dari push yang diketuk saat app di latar.
  Stream<String?> get routeOpens;
  Stream<PushMessage> get foreground;
}

/// Dipakai saat Firebase belum dikonfigurasi: tidak ada token, tidak ada push.
class NoopPushClient implements PushClient {
  const NoopPushClient();

  @override
  Future<String?> token() async => null;
  @override
  Stream<String> get tokenRefreshes => const Stream.empty();
  @override
  Future<PushPermission> permission() async => PushPermission.granted;
  @override
  Future<PushPermission> requestPermission() async => PushPermission.granted;
  @override
  Future<String?> initialRoute() async => null;
  @override
  Stream<String?> get routeOpens => const Stream.empty();
  @override
  Stream<PushMessage> get foreground => const Stream.empty();
}

class FirebasePushClient implements PushClient {
  FirebasePushClient([FirebaseMessaging? messaging])
    : _m = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _m;

  static PushPermission _map(AuthorizationStatus s) => switch (s) {
    AuthorizationStatus.authorized ||
    AuthorizationStatus.provisional => PushPermission.granted,
    AuthorizationStatus.denied ||
    AuthorizationStatus.deniedPermanently => PushPermission.denied,
    AuthorizationStatus.notDetermined => PushPermission.notDetermined,
  };

  @override
  Future<String?> token() async {
    try {
      // getToken ditandai usang demi pendaftaran FID, tetapi FID nonaktif secara default dan backend
      // mengirim lewat FCM HTTP v1 dengan token pendaftaran, jadi token klasik ini yang benar.
      // ignore: deprecated_member_use
      return await _m.getToken();
    } on Object {
      return null;
    }
  }

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefreshes => _m.onTokenRefresh;

  @override
  Future<PushPermission> permission() async =>
      _map((await _m.getNotificationSettings()).authorizationStatus);

  @override
  Future<PushPermission> requestPermission() async =>
      _map((await _m.requestPermission()).authorizationStatus);

  @override
  Future<String?> initialRoute() async =>
      (await _m.getInitialMessage())?.data['route'] as String?;

  @override
  Stream<String?> get routeOpens => FirebaseMessaging.onMessageOpenedApp.map(
    (m) => m.data['route'] as String?,
  );

  @override
  Stream<PushMessage> get foreground => FirebaseMessaging.onMessage.map(
    (m) => PushMessage(
      title: m.notification?.title,
      body: m.notification?.body,
      route: m.data['route'] as String?,
    ),
  );
}

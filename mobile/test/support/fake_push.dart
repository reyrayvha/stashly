import 'dart:async';

import 'package:stashly/core/push/push_client.dart';

/// PushClient palsu: token, izin, dan peristiwa push dikendalikan test.
class FakePushClient implements PushClient {
  FakePushClient({
    this.tokenValue = 'tok-aaaaaaaaaa',
    this.perm = PushPermission.notDetermined,
    this.initial,
  });

  String? tokenValue;
  PushPermission perm;
  String? initial;
  int requested = 0;

  final refresh = StreamController<String>.broadcast();
  final opens = StreamController<String?>.broadcast();
  final fg = StreamController<PushMessage>.broadcast();

  @override
  Future<String?> token() async => tokenValue;
  @override
  Stream<String> get tokenRefreshes => refresh.stream;
  @override
  Future<PushPermission> permission() async => perm;
  @override
  Future<PushPermission> requestPermission() async {
    requested++;
    perm = PushPermission.granted;
    return perm;
  }

  @override
  Future<String?> initialRoute() async => initial;
  @override
  Stream<String?> get routeOpens => opens.stream;
  @override
  Stream<PushMessage> get foreground => fg.stream;
}

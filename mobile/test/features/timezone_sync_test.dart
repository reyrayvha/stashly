import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/device.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

class _FakeDevice extends Device {
  _FakeDevice(this.tz);

  String? tz;

  @override
  Future<String?> timeZone() async => tz;
}

Future<FakeAdapter> _open(
  WidgetTester tester,
  _FakeDevice device,
  List<Object> responses, {
  bool signedIn = true,
}) async {
  final fake = fakeApi([...responses]);
  await AppHarness.start(
    tester,
    FakeAuthRepository(initial: signedIn ? FakeAuthRepository.demo : null),
    overrides: [
      apiProvider.overrideWithValue(fake.api),
      deviceProvider.overrideWithValue(device),
    ],
  );
  await _settle(tester);
  return fake.adapter;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<void> _resume(WidgetTester tester) async {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await _settle(tester);
}

List<String> _calls(FakeAdapter a) => [
  for (final r in a.requests) '${r.method} ${r.path}',
];

void main() {
  testWidgets('AUTH-007 different_device_zone_is_saved_silently', (
    tester,
  ) async {
    final a = await _open(tester, _FakeDevice('Asia/Makassar'), [
      FakeAdapter.json(200, meJson()),
      FakeAdapter.json(200, meJson()),
    ]);
    expect(_calls(a), ['GET /me', 'PATCH /me']);
    expect(a.requests.last.data, {'tz': 'Asia/Makassar'});
  });

  testWidgets('AUTH-007 same_zone_sends_no_update', (tester) async {
    final a = await _open(tester, _FakeDevice('Asia/Jakarta'), [
      FakeAdapter.json(200, meJson()),
    ]);
    expect(_calls(a), ['GET /me']);
  });

  testWidgets('AUTH-007 zone_changed_while_in_background_syncs_on_resume', (
    tester,
  ) async {
    final device = _FakeDevice('Asia/Jakarta');
    final a = await _open(tester, device, [
      FakeAdapter.json(200, meJson()),
      FakeAdapter.json(200, meJson()),
      FakeAdapter.json(200, meJson()),
    ]);
    device.tz = 'Asia/Jayapura';
    await _resume(tester);
    expect(_calls(a), ['GET /me', 'GET /me', 'PATCH /me']);
    expect(a.requests.last.data, {'tz': 'Asia/Jayapura'});
  });

  testWidgets('AUTH-007 failure_is_silent_and_retried_on_next_open', (
    tester,
  ) async {
    final a = await _open(tester, _FakeDevice('Asia/Makassar'), [
      FakeAdapter.json(503, {'code': 'UNAVAILABLE', 'message': 'gangguan'}),
      FakeAdapter.json(200, meJson()),
      FakeAdapter.json(200, meJson()),
    ]);
    expect(find.text('gangguan'), findsNothing);
    await _resume(tester);
    expect(_calls(a).last, 'PATCH /me');
  });

  testWidgets('AUTH-007 nothing_is_sent_when_signed_out_or_zone_unknown', (
    tester,
  ) async {
    final out = await _open(
      tester,
      _FakeDevice('Asia/Makassar'),
      [],
      signedIn: false,
    );
    expect(out.requests, isEmpty);
    await tester.pumpWidget(const SizedBox());
    final unknown = await _open(tester, _FakeDevice(null), []);
    expect(unknown.requests, isEmpty);
  });
}

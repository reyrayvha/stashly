@Tags(['golden'])
library;

import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/features/co_save/vault_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

/// Golden Co-Save (T003-14): 4 anggota (mockup), 1 anggota (baru dibuat), dan brankas tercapai.
/// PNG acuan dibuat di Linux lewat workflow "Mobile goldens".
Future<void> _shot(
  WidgetTester tester,
  Map<String, Object?> vault,
  List<Map<String, Object?>> entries,
  String file,
) async {
  final fake = fakeApi([ledgerPage(entries)]);
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: [
      apiProvider.overrideWithValue(fake.api),
      vaultsProvider.overrideWith(
        (ref) async => [VaultSummary.fromJson(vault)],
      ),
      vaultProvider.overrideWith(
        (ref, id) async => VaultDetail.fromJson(vault),
      ),
    ],
  );
  tester.view.physicalSize = const Size(390, 1500);
  app.router.go('/co-save');
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(file));
}

void main() {
  testWidgets('VLT-022 co_save_four_members_reference_golden', (tester) async {
    await _shot(tester, vaultJson(), [
      entryJson(
        id: 'e1',
        author: 'Nadia',
        amount: 300000,
        at: DateTime(2026, 12, 12, 19, 40),
      ),
      entryJson(
        id: 'e2',
        author: 'Raka',
        amount: 250000,
        at: DateTime(2026, 12, 11, 9, 15),
      ),
      entryJson(
        id: 'e3',
        author: 'Bima',
        amount: 400000,
        at: DateTime(2026, 12, 10, 21, 5),
      ),
    ], 'goldens/co_save_reference.png');
  });

  testWidgets('VLT-001 co_save_one_member_new_vault_golden', (tester) async {
    await _shot(
      tester,
      vaultJson(
        name: 'Kado Teman',
        total: 0,
        target: 2000000,
        percent: 0,
        members: [vaultMember('Raka', 0, 'blue', 'circle', role: 'owner')],
      ),
      [],
      'goldens/co_save_new.png',
    );
  });

  testWidgets('VLT-031 co_save_reached_100_percent_golden', (tester) async {
    await _shot(
      tester,
      vaultJson(
        total: 10000000,
        percent: 100,
        members: [
          vaultMember('Raka', 3000000, 'blue', 'circle', role: 'owner'),
          vaultMember('Nadia', 3500000, 'red', 'square'),
          vaultMember('Bima', 3500000, 'yellow', 'triangle'),
        ],
      ),
      [entryJson(id: 'e1', author: 'Bima', amount: 500000)],
      'goldens/co_save_reached.png',
    );
  });
}

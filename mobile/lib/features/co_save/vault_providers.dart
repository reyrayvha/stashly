import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';

/// Brankas milik pengguna (anggota), untuk daftar dan Home (VLT-008: hanya yang diikuti).
final vaultsProvider = FutureProvider<List<VaultSummary>>((ref) async {
  try {
    return await ref.watch(apiProvider).vaults.listVaults();
  } on Object catch (e) {
    throw ApiFailure.from(e);
  }
});

/// Detail satu brankas: anggota, kontribusi tiap anggota, `others_contribution` (VLT-020, 021).
final vaultProvider = FutureProvider.family<VaultDetail, String>((
  ref,
  id,
) async {
  try {
    return await ref.watch(apiProvider).vaults.getVault(vaultId: id);
  } on Object catch (e) {
    throw ApiFailure.from(e);
  }
});

/// Halaman ledger brankas (VLT-012): terbaru dulu, cursor, halaman berikutnya hanya lewat jaringan.
class VaultEntries {
  const VaultEntries({
    required this.items,
    this.nextCursor,
    this.loadingMore = false,
    this.moreError,
  });

  final List<LedgerEntry> items;
  final String? nextCursor;
  final bool loadingMore;
  final String? moreError;
}

class VaultEntriesNotifier extends AsyncNotifier<VaultEntries> {
  VaultEntriesNotifier(this.vaultId);

  final String vaultId;

  Future<LedgerPage> _fetch(String? cursor) async {
    try {
      return await ref
          .read(apiProvider)
          .vaults
          .listVaultEntries(vaultId: vaultId, cursor: cursor);
    } on Object catch (e) {
      throw ApiFailure.from(e);
    }
  }

  @override
  Future<VaultEntries> build() async {
    final page = await _fetch(null);
    return VaultEntries(items: page.items, nextCursor: page.nextCursor);
  }

  Future<void> loadMore() async {
    final cur = state.value;
    if (cur == null || cur.nextCursor == null || cur.loadingMore) return;
    state = AsyncData(
      VaultEntries(
        items: cur.items,
        nextCursor: cur.nextCursor,
        loadingMore: true,
      ),
    );
    try {
      final page = await _fetch(cur.nextCursor);
      if (!ref.mounted) return;
      state = AsyncData(
        VaultEntries(
          items: [...cur.items, ...page.items],
          nextCursor: page.nextCursor,
        ),
      );
    } on ApiFailure catch (e) {
      if (!ref.mounted) return;
      state = AsyncData(
        VaultEntries(
          items: cur.items,
          nextCursor: cur.nextCursor,
          moreError: e.message,
        ),
      );
    }
  }
}

final vaultEntriesProvider =
    AsyncNotifierProvider.family<VaultEntriesNotifier, VaultEntries, String>(
      VaultEntriesNotifier.new,
    );

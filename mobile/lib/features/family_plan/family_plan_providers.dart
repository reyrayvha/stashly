import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';

/// Family plan milik host beserta anggota dan status bayar periode berjalan (FAM-020, 024).
class FamilyPlansNotifier extends AsyncNotifier<List<FamilyPlan>> {
  @override
  Future<List<FamilyPlan>> build() async {
    try {
      return await ref.watch(apiProvider).familyPlans.listFamilyPlans();
    } on Object catch (e) {
      throw ApiFailure.from(e);
    }
  }

  /// Membalik status bayar anggota non-host untuk periode berjalan plan (FAM-021). Mengembalikan
  /// `null` bila berhasil, selain itu kegagalannya. 404/409 memuat ulang daftar karena data basi.
  Future<ApiFailure?> togglePayment(
    FamilyPlan plan,
    FamilyPlanMember member,
  ) async {
    if (member.isHost) return null; // FAM-022: status host tetap lunas.
    final next = member.status == PaymentStatus.paid
        ? PaymentStatus.unpaid
        : PaymentStatus.paid;
    try {
      final updated = await ref
          .read(apiProvider)
          .familyPlans
          .setPaymentStatus(
            planId: plan.id,
            memberId: member.id,
            period: plan.period,
            body: PaymentInput(status: next),
          );
      final current = state.value;
      if (current != null) {
        state = AsyncData([
          for (final p in current) p.id == updated.id ? updated : p,
        ]);
      }
      return null;
    } on Object catch (e) {
      final f = ApiFailure.from(e);
      if (f is NotFoundFailure || f is ConflictFailure) ref.invalidateSelf();
      return f;
    }
  }
}

final familyPlansProvider =
    AsyncNotifierProvider<FamilyPlansNotifier, List<FamilyPlan>>(
      FamilyPlansNotifier.new,
    );

/// `5/6` per id plan untuk tautan PATUNGAN di Radar (SUB-032). Kosong bila daftar plan gagal dimuat.
final familySlotsProvider = FutureProvider<Map<String, String>>((ref) async {
  try {
    final plans = await ref.watch(familyPlansProvider.future);
    return {for (final p in plans) p.id: '${p.filledSlots}/${p.totalSlots}'};
  } on Object {
    return const {};
  }
});

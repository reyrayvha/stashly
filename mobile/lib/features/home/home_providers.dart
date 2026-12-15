import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';

/// Seluruh data Home dalam satu request (HOME-040). Kegagalan dilempar sebagai [ApiFailure].
final dashboardProvider = FutureProvider<Dashboard>((ref) async {
  try {
    return await ref.watch(apiProvider).dashboard.getDashboard();
  } on Object catch (e) {
    throw ApiFailure.from(e);
  }
});

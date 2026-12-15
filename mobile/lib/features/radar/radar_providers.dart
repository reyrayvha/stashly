import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';

/// Langganan aktif beserta `monthly_gross` dan `active_count`, terurut `next_due_date` naik (SUB-003, SUB-030).
final subscriptionsProvider = FutureProvider<SubscriptionList>((ref) async {
  try {
    return await ref.watch(apiProvider).subscriptions.listSubscriptions();
  } on Object catch (e) {
    throw ApiFailure.from(e);
  }
});

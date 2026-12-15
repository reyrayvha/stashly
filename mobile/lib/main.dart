import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'app.dart';
import 'core/api_providers.dart';
import 'core/auth/auth_providers.dart';
import 'core/auth/firebase_auth_repository.dart';
import 'core/env.dart';
import 'core/push/push_client.dart';
import 'core/push/push_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Tanpa percobaan ulang otomatis: kegagalan API ditampilkan dengan tombol Coba lagi.
  FirebaseAuthRepository? auth;
  try {
    await Firebase.initializeApp();
    await GoogleSignIn.instance.initialize(
      serverClientId: Env.googleServerClientId.isEmpty
          ? null
          : Env.googleServerClientId,
    );
    auth = FirebaseAuthRepository();
  } on Object {
    // Firebase belum dikonfigurasi di build ini (mis. google-services.json belum ada):
    // app tetap terbuka dan layar login menjelaskan bahwa login belum tersedia.
    auth = null;
  }
  runApp(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        if (auth != null) ...[
          authRepositoryProvider.overrideWithValue(auth),
          tokenSourceProvider.overrideWithValue(auth),
          pushClientProvider.overrideWithValue(FirebasePushClient()),
        ],
      ],
      child: const StashlyApp(),
    ),
  );
}

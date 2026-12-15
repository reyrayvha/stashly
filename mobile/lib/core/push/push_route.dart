final _id = RegExp(r'^[A-Za-z0-9-]{1,64}$');

/// Rute tujuan dari `data.route` push, hanya dari whitelist (`/radar`, `/home`, brankas). Path lain
/// jatuh ke `/home`. Backend mengirim `/vaults/{id}`; app memakai `/co-save/{id}`. Null = bukan push.
String? resolvePushRoute(String? raw) {
  if (raw == null) return null;
  const fixed = {'/radar', '/home'};
  if (fixed.contains(raw)) return raw;
  for (final prefix in ['/vaults/', '/co-save/']) {
    if (raw.startsWith(prefix)) {
      final id = raw.substring(prefix.length);
      if (_id.hasMatch(id)) return '/co-save/$id';
    }
  }
  return '/home';
}

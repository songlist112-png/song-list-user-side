import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/env.dart';

class SyncAccountChanged implements Exception {
  const SyncAccountChanged();
  @override
  String toString() => 'Synchronization account changed';
}

/// A sync run never borrows credentials from a later signed-in account.
class SyncSession {
  SyncSession(this.session, this.currentSession);

  final Session session;
  final Session? Function() currentSession;

  void checkCurrent() {
    if (currentSession()?.user.id != session.user.id) {
      throw const SyncAccountChanged();
    }
  }

  SupabaseClient createClient({
    String url = Env.supabaseUrl,
    String key = Env.supabaseAnonKey,
  }) => SupabaseClient(
    url,
    key,
    accessToken: () async {
      checkCurrent();
      return session.accessToken;
    },
  );
}

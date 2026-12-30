import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/sync_service.dart';
import '../../../../database/isar_database.dart';
import '../../data/datasources/local_settings_datasource.dart';
import '../../data/datasources/remote_settings_datasource.dart';
import '../../data/repositories/settings_repository_impl.dart';
import '../../domain/entities/user_preferences.dart';
import '../../domain/repositories/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  final syncService = ref.read(syncServiceProvider);
  return SettingsRepositoryImpl(
    isar: IsarDatabase.instance,
    userId: () => Supabase.instance.client.auth.currentUser?.id,
    local: LocalSettingsDataSource(),
    remote: RemoteSettingsDataSource(),
    onSyncNeeded: syncService.synchronize,
  );
});

/// Holds the loaded preferences and propagates updates to storage.
final settingsProvider =
    StateNotifierProvider<SettingsController, AsyncValue<UserPreferences>>((
      ref,
    ) {
      return SettingsController(ref.watch(settingsRepositoryProvider));
    });

class SettingsController extends StateNotifier<AsyncValue<UserPreferences>> {
  SettingsController(this._repository) : super(const AsyncValue.loading()) {
    _load();
  }

  final SettingsRepository _repository;
  int _loadRevision = 0;

  Future<void> _load({bool preferRemote = false}) async {
    final revision = ++_loadRevision;
    try {
      final preferences = await _repository.load(preferRemote: preferRemote);
      if (revision == _loadRevision) state = AsyncValue.data(preferences);
    } catch (error, stackTrace) {
      if (revision == _loadRevision) {
        state = AsyncValue.error(error, stackTrace);
      }
    }
  }

  Future<void> reloadFromRemote() => _load(preferRemote: true);

  /// Applies the lyrics zoom multiplier locally and persists it.
  ///
  /// The state is updated optimistically because the local write already
  /// succeeded once the awaited save completes. A remote push failure still
  /// throws so the caller can surface it without losing the local change.
  Future<void> updateLyricsFontScale(double scale) async {
    final clamped = scale.clamp(
      UserPreferences.minLyricsFontScale,
      UserPreferences.maxLyricsFontScale,
    );
    final current = state.valueOrNull ?? const UserPreferences();
    final updated = current.copyWith(lyricsFontScale: clamped);
    state = AsyncValue.data(updated);
    await _repository.save(updated);
  }

  Future<void> updateDarkMode(bool enabled) async {
    final previous = state.valueOrNull ?? const UserPreferences();
    final updated = previous.copyWith(darkMode: enabled);
    await _persistWithRollback(previous, updated);
  }

  Future<void> updateViewMode(bool enabled) async {
    final previous = state.valueOrNull ?? const UserPreferences();
    final updated = previous.copyWith(viewMode: enabled);
    await _persistWithRollback(previous, updated);
  }

  Future<void> updateWideSongColumns(bool enabled) async {
    final previous = state.valueOrNull ?? const UserPreferences();
    final updated = previous.copyWith(wideSongColumns: enabled);
    await _persistWithRollback(previous, updated);
  }

  Future<void> updateShowLabels(bool enabled) async {
    final previous = state.valueOrNull ?? const UserPreferences();
    final updated = previous.copyWith(showLabels: enabled);
    await _persistWithRollback(previous, updated);
  }

  Future<void> _persistWithRollback(
    UserPreferences previous,
    UserPreferences updated,
  ) async {
    state = AsyncValue.data(updated);
    try {
      await _repository.save(updated);
    } catch (_) {
      state = AsyncValue.data(previous);
      rethrow;
    }
  }
}

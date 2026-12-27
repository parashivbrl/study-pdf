import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/library/document_library.dart';
import '../core/models/app_settings.dart';
import '../core/models/library_document.dart';
import '../core/storage/json_store.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be overridden in main()');
});

final jsonStoreProvider = Provider<JsonStore>((ref) {
  return JsonStore(ref.watch(sharedPreferencesProvider));
});

final documentLibraryProvider = Provider<DocumentLibrary>((ref) {
  return DocumentLibrary(ref.watch(jsonStoreProvider));
});

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

class SettingsNotifier extends Notifier<AppSettings> {
  static const _key = 'app.settings';

  @override
  AppSettings build() {
    final json = ref.watch(jsonStoreProvider).readMap(_key);
    if (json == null) return const AppSettings();
    return AppSettings.fromJson(json);
  }

  Future<void> update(AppSettings settings) async {
    state = settings;
    await ref.read(jsonStoreProvider).writeMap(_key, settings.toJson());
  }

  Future<void> patch(AppSettings Function(AppSettings current) transform) {
    return update(transform(state));
  }
}

final libraryProvider =
    NotifierProvider<LibraryNotifier, List<LibraryDocument>>(
      LibraryNotifier.new,
    );

class LibraryNotifier extends Notifier<List<LibraryDocument>> {
  @override
  List<LibraryDocument> build() {
    return ref.watch(documentLibraryProvider).documents();
  }

  Future<void> refresh() async {
    state = ref.read(documentLibraryProvider).documents();
  }

  Future<LibraryDocument> importPdf({
    required String sourcePath,
    required String originalName,
    List<int>? bytes,
  }) async {
    final document = await ref
        .read(documentLibraryProvider)
        .importPdf(
          sourcePath: sourcePath,
          originalName: originalName,
          bytes: bytes,
        );
    await refresh();
    return document;
  }

  Future<void> remove(String id) async {
    await ref.read(documentLibraryProvider).remove(id);
    await refresh();
  }

  Future<void> rename(String id, String title) async {
    await ref.read(documentLibraryProvider).rename(id, title);
    await refresh();
  }
}

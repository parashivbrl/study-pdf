import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/library_document.dart';
import '../models/reading_progress.dart';
import '../pdf/pdf_thumbnail.dart';
import '../storage/json_store.dart';

class DocumentLibrary {
  DocumentLibrary(this._store);

  static const _documentsKey = 'library.documents';
  static const _progressKey = 'library.progress';
  static const _lastDocumentKey = 'library.lastDocument';
  static const _uuid = Uuid();

  final JsonStore _store;
  Directory? _libraryDir;

  Future<Directory> libraryDirectory() async {
    if (_libraryDir != null) return _libraryDir!;
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(root.path, 'library'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _libraryDir = dir;
    return dir;
  }

  Future<String> pathFor(LibraryDocument document) async {
    final dir = await libraryDirectory();
    return p.join(dir.path, document.fileName);
  }

  Future<String> thumbnailPathFor(LibraryDocument document) async {
    final dir = await libraryDirectory();
    return p.join(dir.path, '${document.id}.png');
  }

  String? lastDocumentId() {
    final json = _store.readMap(_lastDocumentKey);
    final id = json?['id'];
    return id is String && id.isNotEmpty ? id : null;
  }

  Future<void> setLastDocumentId(String? id) {
    if (id == null) {
      return _store.writeMap(_lastDocumentKey, {});
    }
    return _store.writeMap(_lastDocumentKey, {'id': id});
  }

  List<LibraryDocument> documents() {
    final items = [
      for (final json in _store.readMapList(_documentsKey))
        LibraryDocument.fromJson(json),
    ];
    items.sort((a, b) => b.lastOpenedAt.compareTo(a.lastOpenedAt));
    return items;
  }

  LibraryDocument? byId(String id) {
    for (final document in documents()) {
      if (document.id == id) return document;
    }
    return null;
  }

  Future<bool> fileExists(LibraryDocument document) async {
    return File(await pathFor(document)).exists();
  }

  Future<LibraryDocument> importPdf({
    required String sourcePath,
    required String originalName,
    List<int>? bytes,
  }) async {
    final dir = await libraryDirectory();
    final sourceFile = File(sourcePath);
    final data = bytes ?? await sourceFile.readAsBytes();
    final existing = _findDuplicate(originalName, data.length);
    if (existing != null && await fileExists(existing)) {
      return touch(existing);
    }

    final id = _uuid.v4();
    final fileName = '$id.pdf';
    final storedPath = p.join(dir.path, fileName);
    await File(storedPath).writeAsBytes(data, flush: true);

    final now = DateTime.now();
    final document = LibraryDocument(
      id: id,
      title: _titleFromName(originalName),
      fileName: fileName,
      byteLength: data.length,
      importedAt: now,
      lastOpenedAt: now,
      originalTitle: _titleFromName(originalName),
    );
    await _saveDocuments([document, ...documents()]);
    await ensureThumbnail(document);
    return document;
  }

  Future<void> ensureThumbnail(LibraryDocument document) async {
    final pngPath = await thumbnailPathFor(document);
    if (await File(pngPath).exists()) return;
    final pdfPath = await pathFor(document);
    if (!await File(pdfPath).exists()) return;
    await writePdfThumbnail(pdfPath: pdfPath, pngPath: pngPath);
  }

  Future<LibraryDocument> touch(LibraryDocument document) async {
    final updated = (byId(document.id) ?? document).copyWith(
      lastOpenedAt: DateTime.now(),
    );
    await _replace(updated);
    return updated;
  }

  Future<LibraryDocument> rename(String id, String title) async {
    final document = byId(id);
    if (document == null) {
      throw StateError('The PDF is no longer in the library.');
    }
    final trimmed = title.trim();
    if (trimmed.isEmpty) throw ArgumentError('The title cannot be empty.');
    final updated = document.copyWith(
      title: trimmed,
      originalTitle: document.originalTitle ?? document.title,
    );
    await _replace(updated);
    return updated;
  }

  Future<void> setBookmarks(String id, List<int> bookmarks) async {
    final document = byId(id);
    if (document == null) {
      throw StateError('The PDF is no longer in the library.');
    }
    final pages = bookmarks.where((page) => page > 0).toSet().toList()..sort();
    await _replace(document.copyWith(bookmarks: pages));
  }

  Future<void> setRotation(String id, int rotation) async {
    final document = byId(id);
    if (document == null) {
      throw StateError('The PDF is no longer in the library.');
    }
    await _replace(document.copyWith(rotation: rotation % 4));
  }

  Future<void> remove(String id) async {
    final current = byId(id);
    if (current != null) {
      final file = File(await pathFor(current));
      if (await file.exists()) {
        await file.delete();
      }
      final thumbnail = File(await thumbnailPathFor(current));
      if (await thumbnail.exists()) {
        await thumbnail.delete();
      }
    }
    await _saveDocuments(documents().where((doc) => doc.id != id).toList());
    final progress = _progressMap()..remove(id);
    await _store.writeMap(_progressKey, progress);
    if (lastDocumentId() == id) {
      await setLastDocumentId(null);
    }
  }

  ReadingProgress? progressFor(String id) {
    final raw = _progressMap()[id];
    if (raw is Map<String, dynamic>) {
      return ReadingProgress.fromJson(raw);
    }
    if (raw is Map) {
      return ReadingProgress.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  Future<void> saveProgress(
    String id,
    ReadingProgress progress, {
    required int pageCount,
  }) async {
    final map = _progressMap();
    map[id] = progress.toJson();
    await _store.writeMap(_progressKey, map);
    final current = byId(id);
    if (current != null &&
        (current.pageCount != pageCount || current.lastPage != progress.page)) {
      await _replace(
        current.copyWith(pageCount: pageCount, lastPage: progress.page),
      );
    }
  }

  LibraryDocument? _findDuplicate(String originalName, int byteLength) {
    final title = _titleFromName(originalName);
    for (final document in documents()) {
      // The stored file name matches when this app's own copy is opened from
      // the Files app.
      if (((document.originalTitle ?? document.title) == title ||
              document.fileName == originalName) &&
          document.byteLength == byteLength) {
        return document;
      }
    }
    return null;
  }

  Future<void> _replace(LibraryDocument document) {
    return _saveDocuments([
      for (final item in documents())
        if (item.id == document.id) document else item,
    ]);
  }

  Future<void> _saveDocuments(List<LibraryDocument> documents) {
    return _store.writeMapList(_documentsKey, [
      for (final document in documents) document.toJson(),
    ]);
  }

  Map<String, Object?> _progressMap() {
    return Map<String, Object?>.from(_store.readMap(_progressKey) ?? {});
  }

  String _titleFromName(String name) {
    final base = p.basenameWithoutExtension(name).trim();
    return base.isEmpty ? 'Untitled PDF' : base;
  }
}

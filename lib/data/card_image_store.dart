import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CardImageStore {
  static const String _prefix = 'card_img:';
  static int _saveCounter = 0;
  final Future<Directory> Function()? _dirProvider;

  CardImageStore._() : _dirProvider = null;
  CardImageStore.forTesting(Future<Directory> Function() dirProvider)
    : _dirProvider = dirProvider;

  static final CardImageStore instance = CardImageStore._();

  Future<Directory> _imageDir() async {
    final provider = _dirProvider;
    final dir = provider != null
        ? await provider()
        : Directory(
            p.join(
              (await getApplicationDocumentsDirectory()).path,
              'kartenwallet_images',
            ),
          );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  bool isStoredRef(String value) => value.startsWith(_prefix);

  Future<String> saveBytes(Uint8List bytes, {required String tag}) async {
    final dir = await _imageDir();
    final safeTag = tag.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName =
        '${safeTag}_${DateTime.now().microsecondsSinceEpoch}_${++_saveCounter}.jpg';
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return '$_prefix$fileName';
  }

  Future<String> persistImageValue(String value, {required String tag}) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty || isStoredRef(trimmed)) return trimmed;
    final bytes = decodeBase64Fallback(trimmed);
    if (bytes == null || bytes.isEmpty) return '';
    return saveBytes(bytes, tag: tag);
  }

  Future<Uint8List?> loadBytes(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;

    if (isStoredRef(trimmed)) {
      final fileName = trimmed.substring(_prefix.length);
      if (fileName.contains('/') ||
          fileName.contains('\\') ||
          fileName.contains('..')) {
        return null;
      }
      try {
        final dir = await _imageDir();
        final file = File(p.join(dir.path, fileName));
        if (!await file.exists()) return null;
        return await file.readAsBytes();
      } catch (_) {
        return null;
      }
    }

    return decodeBase64Fallback(trimmed);
  }

  Future<void> deleteRef(String value) async {
    final trimmed = value.trim();
    if (!isStoredRef(trimmed)) return;
    final fileName = trimmed.substring(_prefix.length);
    if (fileName.contains('/') ||
        fileName.contains('\\') ||
        fileName.contains('..')) {
      return;
    }
    try {
      final dir = await _imageDir();
      final file = File(p.join(dir.path, fileName));
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  Future<void> pruneOrphanedRefs(Set<String> activeRefs) async {
    try {
      final keepFileNames = <String>{
        for (final ref in activeRefs)
          if (isStoredRef(ref.trim())) ref.trim().substring(_prefix.length),
      };
      final dir = await _imageDir();
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (!keepFileNames.contains(name)) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  static Uint8List? decodeBase64Fallback(String raw) {
    final cleaned = raw.contains(',') ? raw.split(',').last.trim() : raw.trim();
    if (cleaned.isEmpty) return null;
    try {
      return base64Decode(cleaned);
    } catch (_) {
      return null;
    }
  }
}

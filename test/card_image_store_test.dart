import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/card_image_store.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CardImageStore', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('kartenwallet_store_test_');
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('isStoredRef erkennt card_img:-Referenzen korrekt', () {
      expect(CardImageStore.instance.isStoredRef('card_img:abc.jpg'), isTrue);
      expect(CardImageStore.instance.isStoredRef('  card_img:abc.jpg'), isFalse);
      expect(
        CardImageStore.instance.isStoredRef('https://example.com/a.png'),
        isFalse,
      );
    });

    test('loadBytes und deleteRef blocken Path-Traversal-Versuche', () async {
      final outsideFile = File(p.join(tempDir.path, 'secret.txt'));
      await outsideFile.writeAsString('geheim');

      final traversalRef = 'card_img:../${p.basename(tempDir.path)}/secret.txt';
      final bytes = await CardImageStore.instance.loadBytes(traversalRef);
      expect(bytes, isNull);

      await CardImageStore.instance.deleteRef(traversalRef);
      expect(await outsideFile.exists(), isTrue);
    });

    test('decodeBase64Fallback dekodiert Data-URLs und Roh-Base64', () {
      const raw = 'aGVsbG8='; // "hello"
      expect(
        CardImageStore.decodeBase64Fallback(raw),
        Uint8List.fromList('hello'.codeUnits),
      );
      expect(
        CardImageStore.decodeBase64Fallback('data:image/jpeg;base64,$raw'),
        Uint8List.fromList('hello'.codeUnits),
      );
      expect(CardImageStore.decodeBase64Fallback('%%%'), isNull);
    });
  });
}

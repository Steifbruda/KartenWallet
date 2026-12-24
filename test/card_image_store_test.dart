import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:karten_wallet/data/card_image_store.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CardImageStore', () {
    late Directory tempDir;
    late CardImageStore store;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp(
        'kartenwallet_store_test_',
      );
      store = CardImageStore.forTesting(() async => tempDir);
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('isStoredRef erkennt card_img:-Referenzen korrekt', () {
      expect(CardImageStore.instance.isStoredRef('card_img:abc.jpg'), isTrue);
      expect(
        CardImageStore.instance.isStoredRef('  card_img:abc.jpg'),
        isFalse,
      );
      expect(
        CardImageStore.instance.isStoredRef('https://example.com/a.png'),
        isFalse,
      );
    });

    test('loadBytes und deleteRef blocken Path-Traversal-Versuche', () async {
      final outsideFile = File(p.join(tempDir.path, 'secret.txt'));
      await outsideFile.writeAsString('geheim');

      final traversalRef = 'card_img:../${p.basename(tempDir.path)}/secret.txt';
      final bytes = await store.loadBytes(traversalRef);
      expect(bytes, isNull);

      await store.deleteRef(traversalRef);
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

    test(
      'saveBytes, loadBytes und deleteRef arbeiten sauber zusammen',
      () async {
        final original = Uint8List.fromList('bilddaten'.codeUnits);
        final ref = await store.saveBytes(original, tag: 'card 1/front');

        expect(store.isStoredRef(ref), isTrue);
        expect(await store.loadBytes(ref), original);

        await store.deleteRef(ref);
        expect(await store.loadBytes(ref), isNull);
      },
    );

    test(
      'persistImageValue speichert Base64 und lässt Refs unverändert',
      () async {
        final b64 = base64Encode('foto'.codeUnits);
        final ref = await store.persistImageValue(
          'data:image/jpeg;base64,$b64',
          tag: 'front',
        );
        expect(store.isStoredRef(ref), isTrue);
        expect(await store.persistImageValue(ref, tag: 'front'), ref);
        expect(await store.persistImageValue('', tag: 'front'), isEmpty);
        expect(await store.persistImageValue('%%%', tag: 'front'), isEmpty);
      },
    );

    test('pruneOrphanedRefs löscht nur unreferenzierte Bilddateien', () async {
      final keepRef = await store.saveBytes(
        Uint8List.fromList([1, 2, 3]),
        tag: 'keep',
      );
      final orphanRef = await store.saveBytes(
        Uint8List.fromList([4, 5, 6]),
        tag: 'orphan',
      );

      await store.pruneOrphanedRefs({keepRef, '', 'not-a-ref'});

      expect(await store.loadBytes(keepRef), isNotNull);
      expect(await store.loadBytes(orphanRef), isNull);
    });
  });
}

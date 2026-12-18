import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/services/backup_file.dart';
import 'package:way/state/providers.dart';

// Backup su file: nome, decodifica dei byte, controllo di forma e giro
// completo export -> file -> import anche con backup molto grandi.

Future<ProviderContainer> _container(PrototypeMode mode) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(Bootstrap(
        mode: mode,
        data: mode == PrototypeMode.proxy
            ? buildProxyData()
            : buildEmptyData())),
  ]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('nome file con la data, zero-padded', () {
    expect(backupFileName(DateTime(2026, 3, 7, 23, 59)),
        'way_backup_2026-03-07.json');
    expect(backupFileName(DateTime(2026, 12, 17)),
        'way_backup_2026-12-17.json');
  });

  group('decodifica byte', () {
    test('UTF-8 semplice e con spazi ai bordi', () {
      expect(decodeBackupBytes(utf8.encode('  {"a":1}\n')), '{"a":1}');
    });

    test('toglie il BOM UTF-8', () {
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode('{"data":{}}')];
      expect(decodeBackupBytes(bytes), '{"data":{}}');
    });

    test('mantiene i caratteri non ASCII', () {
      expect(decodeBackupBytes(utf8.encode('{"n":"caffè ☕"}')),
          '{"n":"caffè ☕"}');
    });

    test('byte non UTF-8 (es. un\'immagine) -> null', () {
      expect(decodeBackupBytes([0xFF, 0xD8, 0xFF, 0xE0, 0x00]), isNull);
    });
  });

  group('controllo di forma', () {
    test('accetta un oggetto con sezione data', () {
      expect(looksLikeBackup('{"schema":2,"data":{}}'), isTrue);
    });

    test('rifiuta testo vuoto, JSON non oggetto, data mancante o rotto', () {
      expect(looksLikeBackup(''), isFalse);
      expect(looksLikeBackup('ciao'), isFalse);
      expect(looksLikeBackup('[1,2]'), isFalse);
      expect(looksLikeBackup('{"schema":2}'), isFalse);
      expect(looksLikeBackup('{"data":[]}'), isFalse);
      // backup troncato, come succede quando gli appunti tagliano il testo
      expect(looksLikeBackup('{"schema":2,"data":{"tasks":[{"id":'), isFalse);
    });
  });

  group('giro completo export -> file -> import', () {
    test('i dati tornano identici, anche col BOM', () async {
      final src = await _container(PrototypeMode.proxy);
      final json = src.read(appProvider.notifier).exportState();
      final bytes = [0xEF, 0xBB, 0xBF, ...utf8.encode(json)];

      final text = decodeBackupBytes(bytes)!;
      expect(looksLikeBackup(text), isTrue);

      final dst = await _container(PrototypeMode.zero);
      expect(dst.read(appProvider.notifier).importState(text), isTrue);
      // L'import ripassa dalla pipeline di scrittura (dormienza, obiettivi):
      // confronto con la stessa sorgente reimportata su se stessa.
      expect(src.read(appProvider.notifier).importState(json), isTrue);
      expect(jsonEncode(dst.read(appProvider).toJson()),
          jsonEncode(src.read(appProvider).toJson()));
    });

    test('un backup di vari MB passa senza problemi', () async {
      final src = await _container(PrototypeMode.proxy);
      final j = jsonDecode(src.read(appProvider.notifier).exportState())
          as Map<String, dynamic>;
      // Gonfia il file oltre i limiti tipici degli appunti (~1 MB).
      j['pad'] = 'x' * (5 * 1024 * 1024);
      final bytes = utf8.encode(jsonEncode(j));
      expect(bytes.length, greaterThan(5 * 1024 * 1024));

      final text = decodeBackupBytes(bytes)!;
      expect(looksLikeBackup(text), isTrue);
      final dst = await _container(PrototypeMode.zero);
      expect(dst.read(appProvider.notifier).importState(text), isTrue);
      expect(dst.read(appProvider).tasks.length,
          src.read(appProvider).tasks.length);
    });
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Backup su file: salvataggio in una cartella scelta dall'utente e import
/// scegliendo il file .json dal dispositivo. Serve perche' il copia/incolla
/// degli appunti non regge i backup lunghi (limiti di clipboard e chat).
///
/// La logica pura (nome file, decodifica, controllo forma) e' separata dalle
/// chiamate al file picker per poterla testare senza piattaforma.

/// Nome del file di backup, con la data cosi' i salvataggi non si sovrascrivono.
String backupFileName(DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'way_backup_${now.year}-${two(now.month)}-${two(now.day)}.json';
}

/// Decodifica i byte di un file di backup in testo JSON.
/// Accetta il BOM UTF-8 (alcuni editor/app lo aggiungono) e spazi ai bordi.
/// Ritorna null se i byte non sono UTF-8 valido.
String? decodeBackupBytes(List<int> bytes) {
  try {
    return normalizeBackupText(utf8.decode(bytes));
  } on FormatException {
    return null;
  }
}

/// Pulisce un testo di backup (da file o appunti): toglie BOM e spazi ai bordi.
String normalizeBackupText(String raw) {
  var s = raw;
  if (s.startsWith('\uFEFF')) s = s.substring(1);
  return s.trim();
}

/// Controllo di forma, senza toccare i dati: e' un backup WAY se e' un oggetto
/// JSON con la sezione "data". La validazione completa resta in importState.
bool looksLikeBackup(String raw) {
  try {
    final j = jsonDecode(raw);
    return j is Map<String, dynamic> && j['data'] is Map<String, dynamic>;
  } catch (_) {
    return false;
  }
}

/// Esito della scelta di un file di backup.
enum BackupPickStatus { ok, cancelled, unreadable }

class BackupPick {
  final BackupPickStatus status;
  final String? text;
  const BackupPick(this.status, [this.text]);
}

/// Apre il selettore file del sistema e legge il backup scelto.
/// FileType.any: i .json arrivati da Drive/WhatsApp/Telegram spesso hanno un
/// MIME generico e verrebbero nascosti da un filtro per estensione.
Future<BackupPick> pickBackupFile() async {
  final res = await FilePicker.platform.pickFiles(
    type: FileType.any,
    withData: true,
  );
  if (res == null || res.files.isEmpty) {
    return const BackupPick(BackupPickStatus.cancelled);
  }
  final f = res.files.single;
  List<int>? bytes = f.bytes;
  if (bytes == null && f.path != null) {
    try {
      bytes = await File(f.path!).readAsBytes();
    } catch (_) {
      bytes = null;
    }
  }
  final text = bytes == null ? null : decodeBackupBytes(bytes);
  if (text == null) return const BackupPick(BackupPickStatus.unreadable);
  return BackupPick(BackupPickStatus.ok, text);
}

/// Salva il backup in una posizione scelta dall'utente (Download, Drive...).
/// Ritorna false se l'utente annulla.
Future<bool> saveBackupFile(String json, DateTime now) async {
  final bytes = Uint8List.fromList(utf8.encode(json));
  final name = backupFileName(now);
  final path = await FilePicker.platform.saveFile(
    fileName: name,
    type: FileType.custom,
    allowedExtensions: const ['json'],
    bytes: bytes,
  );
  if (path == null) return false;
  // Desktop: saveFile restituisce solo il percorso, la scrittura e' nostra.
  // Mobile: il plugin ha gia' scritto i byte.
  if (!Platform.isAndroid && !Platform.isIOS) {
    await File(path).writeAsBytes(bytes, flush: true);
  }
  return true;
}

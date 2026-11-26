import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../data/dates.dart';
import '../models/app_data.dart';
import '../models/models.dart';

class Reminder {
  const Reminder(this.when, this.text);
  final DateTime when;
  final String text;
}

/// Notifiche locali per-task ricavate dai domini (giorni + finestra oraria):
/// "è il momento" all'ora di inizio, "scade tra 30 minuti" prima della fine.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'way_reminders',
      'Promemoria WAY',
      channelDescription: 'Disponibilità e scadenze delle task',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_stat_image',
    ),
    // iOS/macOS: senza questo blocco su iOS non viene mostrato NULLA.
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(await FlutterTimezone.getLocalTimezone()));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('UTC'));
    }
    const android = AndroidInitializationSettings('@drawable/ic_stat_image');
    // iOS: chiedo i permessi al primo avvio (alert/badge/suono). Senza le
    // DarwinInitializationSettings il plugin su iOS non chiede nulla e non
    // mostra notifiche, in debug come in release.
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: darwin, macOS: darwin),
    );

    // Android: canale + permesso notifiche (Android 13+).
    final a = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    await a?.createNotificationChannel(const AndroidNotificationChannel(
      'way_reminders',
      'Promemoria WAY',
      description: 'Disponibilità e scadenze delle task',
      importance: Importance.high,
    ));

    // iOS: richiesta esplicita (ridondante con le init settings ma robusta se
    // il permesso era stato negato e poi riconcesso dalle impostazioni).
    final i = _plugin.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    await i?.requestPermissions(alert: true, badge: true, sound: true);
    final m = _plugin.resolvePlatformSpecificImplementation<
        MacOSFlutterLocalNotificationsPlugin>();
    await m?.requestPermissions(alert: true, badge: true, sound: true);
  }

  /// Promemoria futuri per i prossimi [horizon] giorni, ordinati.
  List<Reminder> reminders(AppData data, {int horizon = 7}) {
    final now = DateTime.now();
    final todayKey = Dates.key(Dates.today());
    final tasks = data.tasksInScope();
    final weeklyDone = <String>{};

    // Messaggi gia' formattati, raggruppati per istante.
    final startMsgs = <DateTime, List<String>>{}; // inizio finestra
    final endMsgs = <DateTime, List<String>>{}; // scadenza (solo complete/measure)

    for (var d = 0; d < horizon; d++) {
      final day = Dates.addDays(Dates.today(), d);
      final wd = Dates.weekdayIndex(day);
      final isToday = Dates.key(day) == todayKey;
      for (final t in tasks) {
        if (!t.days.contains(wd)) continue;
        if (t.period == DomainPeriod.weekly) {
          final wk = '${t.id}|${Dates.key(Dates.mondayOf(day))}';
          if (weeklyDone.contains(wk)) continue;
          weeklyDone.add(wk);
        }
        final a = DateTime(day.year, day.month, day.day, t.start, 0);

        switch (t.kind) {
          case TaskKind.complete:
          case TaskKind.measure:
            // Niente promemoria se la task e' gia' completata oggi.
            if (isToday && data.percentOf(t, day) >= 100) continue;
            if (a.isAfter(now)) {
              (startMsgs[a] ??= <String>[]).add('${t.name}: è il momento');
            }
            final warnH = (t.end - 1).clamp(0, 23);
            final w = DateTime(day.year, day.month, day.day, warnH, 30);
            if (w.isAfter(now)) {
              (endMsgs[w] ??= <String>[]).add('${t.name}: scade tra 30 minuti');
            }
          case TaskKind.maintenance:
            // Stato passivo: un solo promemoria gentile, nessuna scadenza.
            if (a.isAfter(now)) {
              (startMsgs[a] ??= <String>[]).add('Mantieni: ${t.name}');
            }
          case TaskKind.abstinence:
            if (a.isAfter(now)) {
              (startMsgs[a] ??= <String>[])
                  .add('${t.name}: un altro giorno pulito');
            }
        }
      }
    }

    final out = <Reminder>[];
    void emit(Map<DateTime, List<String>> groups, String Function(int) many) {
      groups.forEach((when, msgs) {
        if (msgs.length > 2) {
          out.add(Reminder(when, many(msgs.length)));
        } else {
          for (final m in msgs) {
            out.add(Reminder(when, m));
          }
        }
      });
    }

    emit(startMsgs, (c) => 'Hai $c task da seguire oggi');
    emit(endMsgs, (c) => '$c task in scadenza tra 30 minuti');

    out.sort((a, b) => a.when.compareTo(b.when));
    return out;
  }

  Reminder? next(AppData data) {
    final r = reminders(data);
    return r.isEmpty ? null : r.first;
  }

  Future<void> scheduleFor(AppData data) async {
    await _plugin.cancelAll();
    var id = 1;
    for (final r in reminders(data)) {
      if (id > 400) break;
      await _one(id++, r);
    }
    await _scheduleBackupReminder();
  }

  /// Promemoria settimanale: ricordati di salvare un backup esterno.
  /// Ricorre ogni domenica alle 20:00 (reinserito a ogni scheduleFor).
  Future<void> _scheduleBackupReminder() async {
    final now = tz.TZDateTime.now(tz.local);
    var when = tz.TZDateTime(tz.local, now.year, now.month, now.day, 20);
    while (when.weekday != DateTime.sunday || !when.isAfter(now)) {
      when = when.add(const Duration(days: 1));
    }
    try {
      await _plugin.zonedSchedule(
        500,
        'WAY — backup',
        'Salva un backup esterno: Profilo, Condividi backup, Drive.',
        when,
        _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (_) {
      // promemoria best-effort: non deve mai rompere lo scheduling principale.
    }
  }

  Future<void> _one(int id, Reminder r) async {
    final when = tz.TZDateTime.from(r.when, tz.local);
    try {
      await _plugin.zonedSchedule(id, 'WAY', r.text, when, _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime);
    } catch (_) {
      await _plugin.zonedSchedule(id, 'WAY', r.text, when, _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime);
    }
  }

  Future<void> sendTest() =>
      _plugin.show(999000, 'WAY — test', 'Se la vedi, le notifiche funzionano.', _details);

  /// Notifica PIANIFICATA (coda vera, non show immediato) tra 1 minuto:
  /// testa il percorso in background e l'affidabilità dello scheduling.
  /// Programma una notifica tra 1 minuto e restituisce una diagnostica leggibile.
  Future<String> sendDelayedTest() async {
    final exact = await canExact();
    final when = tz.TZDateTime.now(tz.local).add(const Duration(minutes: 1));
    String mode;
    try {
      await _plugin.zonedSchedule(
        999001,
        'WAY — test tra 1 minuto',
        'Se la vedi, le notifiche programmate funzionano.',
        when,
        _details,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
      mode = exact ? 'esatta' : 'INESATTA (Android la ritarda)';
    } catch (e) {
      mode = 'ERRORE: $e';
    }
    final pending = await pendingCount();
    final hh = when.hour.toString().padLeft(2, '0');
    final mm = when.minute.toString().padLeft(2, '0');
    return 'Fuso: ${tz.local.name}\n'
        'Programmata per: $hh:$mm\n'
        'Modalità: $mode\n'
        'In coda: $pending';
  }

  /// Apre le impostazioni per concedere le sveglie esatte (Android 12+).
  Future<void> requestExact() async {
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestExactAlarmsPermission();
  }

  /// Le "sveglie esatte" sono concesse? (causa n.1 delle notifiche che non partono)
  Future<bool> canExact() async {
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return (await a?.canScheduleExactNotifications()) ?? false;
  }

  Future<int> pendingCount() async =>
      (await _plugin.pendingNotificationRequests()).length;
}

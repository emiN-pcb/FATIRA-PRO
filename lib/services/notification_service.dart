import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/models.dart';
import 'db_service.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (!_isAndroid) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Europe/Istanbul'));
    } catch (_) {}

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: androidInit));
    final androidPlugin =
        _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    _ready = true;

    await tumBildirimleriPlanla();
  }

  Future<void> tumBildirimleriPlanla() async {
    if (!_ready || !_isAndroid) return;
    await _plugin.cancelAll();

    final simdi = tz.TZDateTime.now(tz.local);
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'fatira_bildirimleri',
        'FATIRA Otomatik Bildirimler',
        channelDescription: 'Ay sonu PDF, 31 Aralık yıllık özet ve sigorta/muayene hatırlatıcıları',
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    for (int offset = 0; offset < 12; offset++) {
      final hedefYil = simdi.year + ((simdi.month - 1 + offset) ~/ 12);
      final hedefAy = ((simdi.month - 1 + offset) % 12) + 1;
      final aySonuGun = DateTime(hedefYil, hedefAy + 1, 0).day;
      final zaman = tz.TZDateTime(tz.local, hedefYil, hedefAy, aySonuGun, 12, 0);

      if (zaman.isAfter(simdi)) {
        final ayAdi = aylarTr[hedefAy - 1];
        await _plugin.zonedSchedule(
          100 + offset,
          'FATIRA • $ayAdi $hedefYil Raporunuz Hazır',
          'Aylık PDF raporunuzu açmak ve paylaşmak için dokunun.',
          zaman,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        );
        if (hedefAy == 12) {
          final yilSonu = tz.TZDateTime(tz.local, hedefYil, 12, 31, 12, 5);
          await _plugin.zonedSchedule(
            900 + offset,
            'FATIRA • $hedefYil Yıllık Özet PDF Hazır',
            '$hedefYil yılı 12 aylık kâr ve firma kapanış raporunuzu inceleyin.',
            yilSonu,
            details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    }

    try {
      final hatirlaticilar = await DbService.instance.hatirlaticilariGetir();
      int nid = 2000;
      for (final h in hatirlaticilar) {
        final bitis = DateTime.tryParse(h.bitisTarihi);
        if (bitis == null) continue;
        for (final gunOnce in [15, 3]) {
          final hedef = bitis.subtract(Duration(days: gunOnce));
          final zaman = tz.TZDateTime(tz.local, hedef.year, hedef.month, hedef.day, 10, 0);
          if (zaman.isAfter(simdi)) {
            final plakaBilgi = h.plakaAd != null ? '${h.plakaAd} • ' : '';
            await _plugin.zonedSchedule(
              nid++,
              'FATIRA Hatırlatma: $plakaBilgi${h.tur}',
              '${h.baslik} için son $gunOnce gün (${tarihTr(h.bitisTarihi)})',
              zaman,
              details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
            );
          }
        }
      }
    } catch (_) {}
  }

  Future<void> testBildirimiGonder() async {
    if (!_ready || !_isAndroid) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails('fatira_bildirimleri', 'FATIRA Otomatik Bildirimler',
          importance: Importance.high, priority: Priority.high),
    );
    await _plugin.show(9999, 'FATIRA Bildirimleri Aktif', 'Ay sonu (12:00), 31 Aralık ve sigorta/muayene hatırlatıcıları hazır!', details);
  }
}

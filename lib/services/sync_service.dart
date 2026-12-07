import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'db_service.dart';

class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const _keyLastSync = 'fatira_last_sync';

  Future<String> sonSyncZamani() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLastSync) ?? 'Henüz senkronize edilmedi';
  }

  Map<String, String> _headers({bool upsert = false}) => {
        'apikey': AppConfig.supabasePublishableKey,
        'Authorization': 'Bearer ${AppConfig.supabasePublishableKey}',
        'Content-Type': 'application/json',
        if (upsert) 'Prefer': 'resolution=merge-duplicates,return=minimal',
      };

  Future<void> _upsertTablo(String tablo, List<Map<String, dynamic>> satirlar) async {
    if (satirlar.isEmpty) return;
    final uri = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/$tablo?on_conflict=id');
    final resp = await http
        .post(uri, headers: _headers(upsert: true), body: jsonEncode(satirlar))
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode >= 300) {
      throw Exception('$tablo gönderim hatası (${resp.statusCode})');
    }
  }

  Future<List<Map<String, dynamic>>> _cekTablo(String tablo, String firmaKodu) async {
    final encoded = Uri.encodeQueryComponent(firmaKodu);
    final uri = Uri.parse('${AppConfig.supabaseUrl}/rest/v1/$tablo?firma_kodu=eq.$encoded&select=*');
    final resp = await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 15));
    if (resp.statusCode >= 300) {
      throw Exception('$tablo çekme hatası (${resp.statusCode})');
    }
    final decoded = jsonDecode(resp.body);
    if (decoded is List) {
      return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
    return [];
  }

  Future<String> senkronizeEt() async {
    try {
      final db = DbService.instance;
      final firmaKodu = await db.firmaKoduGetir();
      if (firmaKodu == null || firmaKodu.isEmpty) return 'Firma kodu seçilmedi.';

      final ySirket = await db.sirketleriGetir(includeDeleted: true);
      final yPlaka = await db.plakalariGetir(includeDeleted: true);
      final yIslem = await db.islemleriGetir(includeDeleted: true);
      final yHatir = await db.hatirlaticilariGetir(includeDeleted: true);

      await _upsertTablo('sirketler', ySirket.map((e) => e.toCloudMap()).toList());
      await _upsertTablo('plakalar', yPlaka.map((e) => e.toCloudMap()).toList());
      await _upsertTablo('islemler', yIslem.map((e) => e.toCloudMap()).toList());
      await _upsertTablo('hatirlaticilar', yHatir.map((e) => e.toCloudMap()).toList());

      final bSirket = await _cekTablo('sirketler', firmaKodu);
      final bPlaka = await _cekTablo('plakalar', firmaKodu);
      final bIslem = await _cekTablo('islemler', firmaKodu);
      final bHatir = await _cekTablo('hatirlaticilar', firmaKodu);

      await db.upsertFromCloud(
        sirketler: bSirket,
        plakalar: bPlaka,
        islemler: bIslem,
        hatirlaticilar: bHatir,
      );

      final now = DateTime.now();
      final zaman =
          '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year} '
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_keyLastSync, zaman);
      return 'Bulut senkronizasyonu tamamlandı ($zaman)';
    } catch (e) {
      return 'Çevrimdışı modda çalışılıyor: $e';
    }
  }
}

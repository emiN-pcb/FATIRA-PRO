import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import 'db_platform_stub.dart' if (dart.library.io) 'db_platform_io.dart';

/// 3 Platformlu Veritabanı Servisi:
/// - Android & Windows: Offline-First SQLite + Bulut Senkronizasyon
/// - iOS Web (PWA): SharedPreferences JSON önbellek + Bulut Senkronizasyon
class DbService {
  DbService._();
  static final DbService instance = DbService._();

  static const _keyFirmaKodu = 'fatira_firma_kodu';
  static const _webStoreKey = 'fatira_web_cache_v1';

  Database? _db;
  String? _aktifFirmaKodu;
  final _uuid = const Uuid();

  // Web önbelleği
  final Map<String, Sirket> _wSirket = {};
  final Map<String, Plaka> _wPlaka = {};
  final Map<String, IslemKaydi> _wIslem = {};
  final Map<String, Hatirlatici> _wHatir = {};
  bool _webLoaded = false;

  Future<String?> firmaKoduGetir() async {
    if (_aktifFirmaKodu != null && _aktifFirmaKodu!.isNotEmpty) return _aktifFirmaKodu;
    final prefs = await SharedPreferences.getInstance();
    _aktifFirmaKodu = prefs.getString(_keyFirmaKodu);
    return _aktifFirmaKodu;
  }

  Future<void> firmaKoduKaydet(String kod) async {
    final temiz = kod.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9\-]'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyFirmaKodu, temiz);
    _aktifFirmaKodu = temiz;
  }

  Future<String> _kodZorunlu() async => (await firmaKoduGetir()) ?? 'YEREL';
  String _nowIso() => DateTime.now().toUtc().toIso8601String();
  String _trLower(String s) => s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase();

  Future<void> init() async {
    if (kIsWeb) {
      await _loadWebCache();
    } else {
      _db ??= await openPlatformDatabase();
    }
  }

  Future<void> _loadWebCache() async {
    if (_webLoaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_webStoreKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final d = jsonDecode(raw) as Map<String, dynamic>;
        for (final m in (d['sirketler'] as List? ?? [])) {
          final s = Sirket.fromMap(Map<String, dynamic>.from(m));
          _wSirket[s.id] = s;
        }
        for (final m in (d['plakalar'] as List? ?? [])) {
          final p = Plaka.fromMap(Map<String, dynamic>.from(m));
          _wPlaka[p.id] = p;
        }
        for (final m in (d['islemler'] as List? ?? [])) {
          final k = IslemKaydi.fromMap(Map<String, dynamic>.from(m));
          _wIslem[k.id] = k;
        }
        for (final m in (d['hatirlaticilar'] as List? ?? [])) {
          final h = Hatirlatici.fromMap(Map<String, dynamic>.from(m));
          _wHatir[h.id] = h;
        }
      } catch (_) {}
    }
    _webLoaded = true;
  }

  Future<void> _saveWebCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _webStoreKey,
      jsonEncode({
        'sirketler': _wSirket.values.map((e) => e.toCloudMap()).toList(),
        'plakalar': _wPlaka.values.map((e) => e.toCloudMap()).toList(),
        'islemler': _wIslem.values.map((e) => e.toCloudMap()).toList(),
        'hatirlaticilar': _wHatir.values.map((e) => e.toCloudMap()).toList(),
      }),
    );
  }

  Future<Database> _needDb() async {
    _db ??= await openPlatformDatabase();
    return _db!;
  }

  // ---------------- ŞİRKETLER ----------------
  Future<List<Sirket>> sirketleriGetir({bool includeDeleted = false}) async {
    final fk = await _kodZorunlu();
    if (kIsWeb) {
      await _loadWebCache();
      final list = _wSirket.values
          .where((s) => s.firmaKodu == fk && (includeDeleted || !s.deleted))
          .toList()
        ..sort((a, b) => a.ad.toLowerCase().compareTo(b.ad.toLowerCase()));
      return list;
    }
    final db = await _needDb();
    final rows = await db.query(
      'sirketler',
      where: includeDeleted ? 'firma_kodu = ?' : 'firma_kodu = ? AND deleted = 0',
      whereArgs: [fk],
      orderBy: 'ad COLLATE NOCASE ASC',
    );
    return rows.map(Sirket.fromMap).toList();
  }

  Future<Sirket> sirketEkle(String ad) async {
    final temiz = ad.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (temiz.isEmpty) throw Exception('Şirket adı boş olamaz.');
    final mevcutlar = await sirketleriGetir();
    if (mevcutlar.any((s) => _trLower(s.ad) == _trLower(temiz))) {
      throw Exception('"$temiz" isimli şirket zaten kayıtlı.');
    }
    final fk = await _kodZorunlu();
    final yeni = Sirket(id: _uuid.v4(), firmaKodu: fk, ad: temiz, renkIndex: mevcutlar.length, updatedAt: _nowIso());
    if (kIsWeb) {
      _wSirket[yeni.id] = yeni;
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.insert('sirketler', yeni.toDbMap());
    }
    return yeni;
  }

  Future<Sirket> sirketBulVeyaEkle(String ad) async {
    final temiz = ad.trim().replaceAll(RegExp(r'\s+'), ' ');
    final mevcutlar = await sirketleriGetir();
    for (final s in mevcutlar) {
      if (_trLower(s.ad) == _trLower(temiz) || _trLower(s.ad).contains(_trLower(temiz))) {
        return s;
      }
    }
    return sirketEkle(temiz);
  }

  Future<void> sirketSil(String id) async {
    final now = _nowIso();
    if (kIsWeb) {
      final s = _wSirket[id];
      if (s != null) {
        _wSirket[id] = Sirket(id: s.id, firmaKodu: s.firmaKodu, ad: s.ad, renkIndex: s.renkIndex, updatedAt: now, deleted: true);
      }
      for (final k in _wIslem.values.where((e) => e.sirketId == id).toList()) {
        _wIslem[k.id] = IslemKaydi(
          id: k.id, firmaKodu: k.firmaKodu, tur: k.tur, kategori: k.kategori,
          sirketId: k.sirketId, plakaId: k.plakaId, tarih: k.tarih, tutar: k.tutar,
          aciklama: k.aciklama, updatedAt: now, deleted: true,
        );
      }
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.update('sirketler', {'deleted': 1, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
      await db.update('islemler', {'deleted': 1, 'updated_at': now}, where: 'sirket_id = ?', whereArgs: [id]);
    }
  }

  // ---------------- PLAKALAR ----------------
  Future<List<Plaka>> plakalariGetir({bool includeDeleted = false}) async {
    final fk = await _kodZorunlu();
    if (kIsWeb) {
      await _loadWebCache();
      final list = _wPlaka.values
          .where((p) => p.firmaKodu == fk && (includeDeleted || !p.deleted))
          .toList()
        ..sort((a, b) => a.plaka.compareTo(b.plaka));
      return list;
    }
    final db = await _needDb();
    final rows = await db.query(
      'plakalar',
      where: includeDeleted ? 'firma_kodu = ?' : 'firma_kodu = ? AND deleted = 0',
      whereArgs: [fk],
      orderBy: 'plaka COLLATE NOCASE ASC',
    );
    return rows.map(Plaka.fromMap).toList();
  }

  Future<Plaka> plakaEkle(String plakaMetni) async {
    final temiz = plakaMetni.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    if (temiz.isEmpty) throw Exception('Plaka boş olamaz.');
    final mevcutlar = await plakalariGetir();
    if (mevcutlar.any((p) => p.plaka.toUpperCase() == temiz)) {
      throw Exception('"$temiz" plakası zaten kayıtlı.');
    }
    final fk = await _kodZorunlu();
    final yeni = Plaka(id: _uuid.v4(), firmaKodu: fk, plaka: temiz, updatedAt: _nowIso());
    if (kIsWeb) {
      _wPlaka[yeni.id] = yeni;
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.insert('plakalar', yeni.toDbMap());
    }
    return yeni;
  }

  Future<Plaka> plakaBulVeyaEkle(String plakaMetni) async {
    final temiz = plakaMetni.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
    final mevcutlar = await plakalariGetir();
    for (final p in mevcutlar) {
      if (p.plaka.replaceAll(' ', '') == temiz.replaceAll(' ', '')) return p;
    }
    return plakaEkle(temiz);
  }

  Future<void> plakaSil(String id) async {
    final now = _nowIso();
    if (kIsWeb) {
      final p = _wPlaka[id];
      if (p != null) {
        _wPlaka[id] = Plaka(id: p.id, firmaKodu: p.firmaKodu, plaka: p.plaka, updatedAt: now, deleted: true);
      }
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.update('plakalar', {'deleted': 1, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
    }
  }

  // ---------------- İŞLEMLER ----------------
  Future<IslemKaydi> islemEkle({
    required String tur,
    String kategori = '',
    String? sirketId,
    String? plakaId,
    required String tarih,
    required double tutar,
    String aciklama = '',
  }) async {
    final fk = await _kodZorunlu();
    final kayit = IslemKaydi(
      id: _uuid.v4(), firmaKodu: fk, tur: tur, kategori: kategori,
      sirketId: sirketId, plakaId: plakaId, tarih: tarih, tutar: tutar,
      aciklama: aciklama.trim(), updatedAt: _nowIso(),
    );
    if (kIsWeb) {
      _wIslem[kayit.id] = kayit;
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.insert('islemler', kayit.toDbMap());
    }
    return kayit;
  }

  Future<void> islemGuncelle({
    required String id,
    required String tur,
    String kategori = '',
    String? sirketId,
    String? plakaId,
    required String tarih,
    required double tutar,
    String aciklama = '',
  }) async {
    final now = _nowIso();
    if (kIsWeb) {
      final fk = await _kodZorunlu();
      _wIslem[id] = IslemKaydi(
        id: id, firmaKodu: fk, tur: tur, kategori: kategori,
        sirketId: sirketId, plakaId: plakaId, tarih: tarih, tutar: tutar,
        aciklama: aciklama.trim(), updatedAt: now,
      );
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.update(
        'islemler',
        {
          'tur': tur, 'kategori': kategori, 'sirket_id': sirketId,
          'plaka_id': plakaId, 'tarih': tarih, 'tutar': tutar,
          'aciklama': aciklama.trim(), 'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> islemSil(String id) async {
    final now = _nowIso();
    if (kIsWeb) {
      final k = _wIslem[id];
      if (k != null) {
        _wIslem[id] = IslemKaydi(
          id: k.id, firmaKodu: k.firmaKodu, tur: k.tur, kategori: k.kategori,
          sirketId: k.sirketId, plakaId: k.plakaId, tarih: k.tarih, tutar: k.tutar,
          aciklama: k.aciklama, updatedAt: now, deleted: true,
        );
      }
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.update('islemler', {'deleted': 1, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<List<IslemKaydi>> islemleriGetir({
    String? turFiltre,
    String? sirketIdFiltre,
    String? plakaIdFiltre,
    int? yil,
    int? ay,
    bool includeDeleted = false,
  }) async {
    final fk = await _kodZorunlu();
    if (kIsWeb) {
      await _loadWebCache();
      final prefix = (yil != null && ay != null)
          ? '${yil.toString().padLeft(4, '0')}-${ay.toString().padLeft(2, '0')}'
          : (yil != null ? yil.toString().padLeft(4, '0') : null);
      final list = _wIslem.values.where((k) {
        if (k.firmaKodu != fk) return false;
        if (!includeDeleted && k.deleted) return false;
        if (turFiltre != null && turFiltre != 'Tümü' && k.tur != turFiltre) return false;
        if (sirketIdFiltre != null && sirketIdFiltre.isNotEmpty && k.sirketId != sirketIdFiltre) return false;
        if (plakaIdFiltre != null && plakaIdFiltre.isNotEmpty && k.plakaId != plakaIdFiltre) return false;
        if (prefix != null && !k.tarih.startsWith(prefix)) return false;
        return true;
      }).map((k) {
        final s = k.sirketId != null ? _wSirket[k.sirketId!] : null;
        final p = k.plakaId != null ? _wPlaka[k.plakaId!] : null;
        return IslemKaydi(
          id: k.id, firmaKodu: k.firmaKodu, tur: k.tur, kategori: k.kategori,
          sirketId: k.sirketId, plakaId: k.plakaId, tarih: k.tarih, tutar: k.tutar,
          aciklama: k.aciklama, updatedAt: k.updatedAt, deleted: k.deleted,
          sirketAd: s?.ad, sirketRenkIndex: s?.renkIndex, plakaAd: p?.plaka,
        );
      }).toList()
        ..sort((a, b) => b.tarih.compareTo(a.tarih));
      return list;
    }

    final db = await _needDb();
    final whereParts = <String>['i.firma_kodu = ?'];
    final args = <dynamic>[fk];
    if (!includeDeleted) whereParts.add('i.deleted = 0');
    if (turFiltre != null && turFiltre != 'Tümü') {
      whereParts.add('i.tur = ?');
      args.add(turFiltre);
    }
    if (sirketIdFiltre != null && sirketIdFiltre.isNotEmpty) {
      whereParts.add('i.sirket_id = ?');
      args.add(sirketIdFiltre);
    }
    if (plakaIdFiltre != null && plakaIdFiltre.isNotEmpty) {
      whereParts.add('i.plaka_id = ?');
      args.add(plakaIdFiltre);
    }
    if (yil != null && ay != null) {
      whereParts.add('substr(i.tarih, 1, 7) = ?');
      args.add('${yil.toString().padLeft(4, '0')}-${ay.toString().padLeft(2, '0')}');
    } else if (yil != null) {
      whereParts.add('substr(i.tarih, 1, 4) = ?');
      args.add(yil.toString().padLeft(4, '0'));
    }

    final rows = await db.rawQuery('''
      SELECT i.*, s.ad AS sirket_ad, s.renk_index AS sirket_renk_index, p.plaka AS plaka_ad
      FROM islemler i
      LEFT JOIN sirketler s ON s.id = i.sirket_id
      LEFT JOIN plakalar p ON p.id = i.plaka_id
      WHERE ${whereParts.join(' AND ')}
      ORDER BY i.tarih DESC, i.updated_at DESC
    ''', args);
    return rows.map(IslemKaydi.fromMap).toList();
  }

  // ---------------- HATIRLATICILAR ----------------
  Future<List<Hatirlatici>> hatirlaticilariGetir({bool includeDeleted = false}) async {
    final fk = await _kodZorunlu();
    if (kIsWeb) {
      await _loadWebCache();
      return _wHatir.values
          .where((h) => h.firmaKodu == fk && (includeDeleted || !h.deleted))
          .map((h) => Hatirlatici(
                id: h.id, firmaKodu: h.firmaKodu, plakaId: h.plakaId, baslik: h.baslik,
                tur: h.tur, bitisTarihi: h.bitisTarihi, notlar: h.notlar,
                updatedAt: h.updatedAt, deleted: h.deleted,
                plakaAd: h.plakaId != null ? _wPlaka[h.plakaId!]?.plaka : null,
              ))
          .toList()
        ..sort((a, b) => a.bitisTarihi.compareTo(b.bitisTarihi));
    }
    final db = await _needDb();
    final whereSql = includeDeleted ? 'h.firma_kodu = ?' : 'h.firma_kodu = ? AND h.deleted = 0';
    final rows = await db.rawQuery('''
      SELECT h.*, p.plaka AS plaka_ad
      FROM hatirlaticilar h
      LEFT JOIN plakalar p ON p.id = h.plaka_id
      WHERE $whereSql
      ORDER BY h.bitis_tarihi ASC
    ''', [fk]);
    return rows.map(Hatirlatici.fromMap).toList();
  }

  Future<Hatirlatici> hatirlaticiEkle({
    String? plakaId,
    required String baslik,
    required String tur,
    required String bitisTarihi,
    String notlar = '',
  }) async {
    final fk = await _kodZorunlu();
    final h = Hatirlatici(
      id: _uuid.v4(), firmaKodu: fk, plakaId: plakaId, baslik: baslik.trim(),
      tur: tur, bitisTarihi: bitisTarihi, notlar: notlar.trim(), updatedAt: _nowIso(),
    );
    if (kIsWeb) {
      _wHatir[h.id] = h;
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.insert('hatirlaticilar', h.toDbMap());
    }
    return h;
  }

  Future<void> hatirlaticiSil(String id) async {
    final now = _nowIso();
    if (kIsWeb) {
      final h = _wHatir[id];
      if (h != null) {
        _wHatir[id] = Hatirlatici(
          id: h.id, firmaKodu: h.firmaKodu, plakaId: h.plakaId, baslik: h.baslik,
          tur: h.tur, bitisTarihi: h.bitisTarihi, notlar: h.notlar, updatedAt: now, deleted: true,
        );
      }
      await _saveWebCache();
    } else {
      final db = await _needDb();
      await db.update('hatirlaticilar', {'deleted': 1, 'updated_at': now}, where: 'id = ?', whereArgs: [id]);
    }
  }

  // ---------------- BULUT BİRLEŞTİRME ----------------
  Future<void> upsertFromCloud({
    required List<Map<String, dynamic>> sirketler,
    required List<Map<String, dynamic>> plakalar,
    required List<Map<String, dynamic>> islemler,
    required List<Map<String, dynamic>> hatirlaticilar,
  }) async {
    if (kIsWeb) {
      await _loadWebCache();
      for (final r in sirketler) {
        final s = Sirket.fromMap(r);
        final ex = _wSirket[s.id];
        if (ex == null || s.updatedAt.compareTo(ex.updatedAt) > 0) _wSirket[s.id] = s;
      }
      for (final r in plakalar) {
        final pl = Plaka.fromMap(r);
        final ex = _wPlaka[pl.id];
        if (ex == null || pl.updatedAt.compareTo(ex.updatedAt) > 0) _wPlaka[pl.id] = pl;
      }
      for (final r in islemler) {
        final k = IslemKaydi.fromMap(r);
        final ex = _wIslem[k.id];
        if (ex == null || k.updatedAt.compareTo(ex.updatedAt) > 0) _wIslem[k.id] = k;
      }
      for (final r in hatirlaticilar) {
        final h = Hatirlatici.fromMap(r);
        final ex = _wHatir[h.id];
        if (ex == null || h.updatedAt.compareTo(ex.updatedAt) > 0) _wHatir[h.id] = h;
      }
      await _saveWebCache();
      return;
    }

    final db = await _needDb();
    await db.transaction((txn) async {
      for (final r in sirketler) {
        final s = Sirket.fromMap(r);
        final ex = await txn.query('sirketler', where: 'id = ?', whereArgs: [s.id]);
        if (ex.isEmpty || s.updatedAt.compareTo(ex.first['updated_at'].toString()) > 0) {
          await txn.insert('sirketler', s.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      for (final r in plakalar) {
        final pl = Plaka.fromMap(r);
        final ex = await txn.query('plakalar', where: 'id = ?', whereArgs: [pl.id]);
        if (ex.isEmpty || pl.updatedAt.compareTo(ex.first['updated_at'].toString()) > 0) {
          await txn.insert('plakalar', pl.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      for (final r in islemler) {
        final k = IslemKaydi.fromMap(r);
        final ex = await txn.query('islemler', where: 'id = ?', whereArgs: [k.id]);
        if (ex.isEmpty || k.updatedAt.compareTo(ex.first['updated_at'].toString()) > 0) {
          await txn.insert('islemler', k.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      for (final r in hatirlaticilar) {
        final h = Hatirlatici.fromMap(r);
        final ex = await txn.query('hatirlaticilar', where: 'id = ?', whereArgs: [h.id]);
        if (ex.isEmpty || h.updatedAt.compareTo(ex.first['updated_at'].toString()) > 0) {
          await txn.insert('hatirlaticilar', h.toDbMap(), conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
    });
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

const List<String> aylarTr = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];

const List<String> aylarKisaTr = [
  'Oca', 'Şub', 'Mar', 'Nis', 'May', 'Haz',
  'Tem', 'Ağu', 'Eyl', 'Eki', 'Kas', 'Ara',
];

const List<String> giderKategorileri = [
  'Yakıt Gideri',
  'Bakım / Tamir',
  'HGS / OGS',
  'Lastik',
  'Sigorta / Kasko',
];

const List<String> hatirlaticiTurleri = [
  'Trafik Sigortası',
  'Kasko',
  'Araç Muayenesi',
  'Bakım / Yağ Değişimi',
  'Diğer Hatırlatıcı',
];

const List<Color> sirketRenkPaleti = [
  Color(0xFF38BDF8),
  Color(0xFF10B981),
  Color(0xFFA78BFA),
  Color(0xFFFB923C),
  Color(0xFF2DD4BF),
  Color(0xFFF472B6),
  Color(0xFF818CF8),
  Color(0xFFA3E635),
  Color(0xFFC084FC),
  Color(0xFF34D399),
  Color(0xFFF87171),
  Color(0xFFFACC15),
];

const Color giderVurguRengi = Color(0xFFFBBF24);
const Color kDeepNavy = Color(0xFF060E1F);
const Color kNavyMid = Color(0xFF0F2140);
const Color kEmerald = Color(0xFF10B981);
const Color kEmeraldBright = Color(0xFF34D399);
const Color kCyanGlow = Color(0xFF38BDF8);
const Color kGold = Color(0xFFFBBF24);

String tutarFormatla(double deger) {
  final f = NumberFormat('#,##0.00', 'tr_TR');
  return '${f.format(deger)} ₺';
}

String tarihTr(String isoTarih) {
  try {
    return DateFormat('dd.MM.yyyy').format(DateTime.parse(isoTarih));
  } catch (_) {
    return isoTarih;
  }
}

String tarihIso(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

double? tutarParse(String metin) {
  var s = metin.trim().replaceAll('₺', '').replaceAll('TL', '').replaceAll(' ', '');
  if (s.isEmpty) return null;
  if (s.contains(',') && s.contains('.')) {
    if (s.lastIndexOf(',') > s.lastIndexOf('.')) {
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      s = s.replaceAll(',', '');
    }
  } else if (s.contains(',')) {
    s = s.replaceAll(',', '.');
  }
  final v = double.tryParse(s);
  if (v == null || v <= 0) return null;
  return double.parse(v.toStringAsFixed(2));
}

class Sirket {
  final String id;
  final String firmaKodu;
  final String ad;
  final int renkIndex;
  final String updatedAt;
  final bool deleted;

  Sirket({
    required this.id,
    required this.firmaKodu,
    required this.ad,
    required this.renkIndex,
    required this.updatedAt,
    this.deleted = false,
  });

  Color get renk => sirketRenkPaleti[renkIndex % sirketRenkPaleti.length];

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'ad': ad,
        'renk_index': renkIndex,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  Map<String, dynamic> toCloudMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'ad': ad,
        'renk_index': renkIndex,
        'updated_at': updatedAt,
        'deleted': deleted,
      };

  factory Sirket.fromMap(Map<String, dynamic> m) => Sirket(
        id: m['id'].toString(),
        firmaKodu: m['firma_kodu']?.toString() ?? '',
        ad: m['ad'].toString(),
        renkIndex: (m['renk_index'] as num?)?.toInt() ?? 0,
        updatedAt: m['updated_at']?.toString() ?? DateTime.now().toUtc().toIso8601String(),
        deleted: m['deleted'] == 1 || m['deleted'] == true,
      );
}

class Plaka {
  final String id;
  final String firmaKodu;
  final String plaka;
  final String updatedAt;
  final bool deleted;

  Plaka({
    required this.id,
    required this.firmaKodu,
    required this.plaka,
    required this.updatedAt,
    this.deleted = false,
  });

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'plaka': plaka,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  Map<String, dynamic> toCloudMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'plaka': plaka,
        'updated_at': updatedAt,
        'deleted': deleted,
      };

  factory Plaka.fromMap(Map<String, dynamic> m) => Plaka(
        id: m['id'].toString(),
        firmaKodu: m['firma_kodu']?.toString() ?? '',
        plaka: m['plaka'].toString(),
        updatedAt: m['updated_at']?.toString() ?? DateTime.now().toUtc().toIso8601String(),
        deleted: m['deleted'] == 1 || m['deleted'] == true,
      );
}

class IslemKaydi {
  final String id;
  final String firmaKodu;
  final String tur;
  final String kategori;
  final String? sirketId;
  final String? plakaId;
  final String tarih;
  final double tutar;
  final String aciklama;
  final String updatedAt;
  final bool deleted;

  final String? sirketAd;
  final int? sirketRenkIndex;
  final String? plakaAd;

  IslemKaydi({
    required this.id,
    required this.firmaKodu,
    required this.tur,
    this.kategori = '',
    this.sirketId,
    this.plakaId,
    required this.tarih,
    required this.tutar,
    this.aciklama = '',
    required this.updatedAt,
    this.deleted = false,
    this.sirketAd,
    this.sirketRenkIndex,
    this.plakaAd,
  });

  Color get vurguRengi {
    if (tur == 'Gider') return giderVurguRengi;
    if (sirketRenkIndex != null) {
      return sirketRenkPaleti[sirketRenkIndex! % sirketRenkPaleti.length];
    }
    return kCyanGlow;
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'tur': tur,
        'kategori': kategori,
        'sirket_id': sirketId,
        'plaka_id': plakaId,
        'tarih': tarih,
        'tutar': tutar,
        'aciklama': aciklama,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  Map<String, dynamic> toCloudMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'tur': tur,
        'kategori': kategori,
        'sirket_id': sirketId,
        'plaka_id': plakaId,
        'tarih': tarih,
        'tutar': tutar,
        'aciklama': aciklama,
        'updated_at': updatedAt,
        'deleted': deleted,
      };

  factory IslemKaydi.fromMap(Map<String, dynamic> m) => IslemKaydi(
        id: m['id'].toString(),
        firmaKodu: m['firma_kodu']?.toString() ?? '',
        tur: m['tur'].toString(),
        kategori: m['kategori']?.toString() ?? '',
        sirketId: m['sirket_id']?.toString(),
        plakaId: m['plaka_id']?.toString(),
        tarih: m['tarih'].toString(),
        tutar: (m['tutar'] as num).toDouble(),
        aciklama: m['aciklama']?.toString() ?? '',
        updatedAt: m['updated_at']?.toString() ?? DateTime.now().toUtc().toIso8601String(),
        deleted: m['deleted'] == 1 || m['deleted'] == true,
        sirketAd: m['sirket_ad']?.toString(),
        sirketRenkIndex: (m['sirket_renk_index'] as num?)?.toInt(),
        plakaAd: m['plaka_ad']?.toString(),
      );
}

class Hatirlatici {
  final String id;
  final String firmaKodu;
  final String? plakaId;
  final String baslik;
  final String tur;
  final String bitisTarihi;
  final String notlar;
  final String updatedAt;
  final bool deleted;
  final String? plakaAd;

  Hatirlatici({
    required this.id,
    required this.firmaKodu,
    this.plakaId,
    required this.baslik,
    required this.tur,
    required this.bitisTarihi,
    this.notlar = '',
    required this.updatedAt,
    this.deleted = false,
    this.plakaAd,
  });

  int get kalanGun {
    try {
      final bitis = DateTime.parse(bitisTarihi);
      final bugun = DateTime.now();
      return bitis.difference(DateTime(bugun.year, bugun.month, bugun.day)).inDays;
    } catch (_) {
      return 999;
    }
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'plaka_id': plakaId,
        'baslik': baslik,
        'tur': tur,
        'bitis_tarihi': bitisTarihi,
        'notlar': notlar,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  Map<String, dynamic> toCloudMap() => {
        'id': id,
        'firma_kodu': firmaKodu,
        'plaka_id': plakaId,
        'baslik': baslik,
        'tur': tur,
        'bitis_tarihi': bitisTarihi,
        'notlar': notlar,
        'updated_at': updatedAt,
        'deleted': deleted,
      };

  factory Hatirlatici.fromMap(Map<String, dynamic> m) => Hatirlatici(
        id: m['id'].toString(),
        firmaKodu: m['firma_kodu']?.toString() ?? '',
        plakaId: m['plaka_id']?.toString(),
        baslik: m['baslik'].toString(),
        tur: m['tur'].toString(),
        bitisTarihi: m['bitis_tarihi'].toString(),
        notlar: m['notlar']?.toString() ?? '',
        updatedAt: m['updated_at']?.toString() ?? DateTime.now().toUtc().toIso8601String(),
        deleted: m['deleted'] == 1 || m['deleted'] == true,
        plakaAd: m['plaka_ad']?.toString(),
      );
}

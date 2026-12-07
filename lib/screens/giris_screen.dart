import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/models.dart';
import '../services/ai_scanner_service.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../widgets/glass_widgets.dart';

class GirisScreen extends StatefulWidget {
  final int refreshTrigger;
  final VoidCallback onDataChanged;
  const GirisScreen({super.key, required this.refreshTrigger, required this.onDataChanged});

  @override
  State<GirisScreen> createState() => _GirisScreenState();
}

class _GirisScreenState extends State<GirisScreen> {
  List<Sirket> _sirketler = [];
  List<Plaka> _plakalar = [];
  List<Hatirlatici> _yaklasanlar = [];
  List<IslemKaydi> _sonIslemler = [];

  double _ayFatura = 0, _ayOdeme = 0, _ayGider = 0;
  List<String> _grafikAylar = [];
  List<double> _grafikFat = [];
  List<double> _grafikOde = [];
  List<double> _grafikGid = [];

  String _aktifTur = 'Fatura';
  String? _seciliSirketId;
  String? _seciliPlakaId;
  String _seciliGiderKat = giderKategorileri.first;
  DateTime _seciliTarih = DateTime.now();

  final _tutarCtrl = TextEditingController();
  final _aciklamaCtrl = TextEditingController();
  bool _kaydediliyor = false;
  bool _taraniyor = false;

  @override
  void initState() {
    super.initState();
    _verileriYukle();
  }

  @override
  void didUpdateWidget(covariant GirisScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) _verileriYukle();
  }

  @override
  void dispose() {
    _tutarCtrl.dispose();
    _aciklamaCtrl.dispose();
    super.dispose();
  }

  Future<void> _verileriYukle() async {
    final s = await DbService.instance.sirketleriGetir();
    final p = await DbService.instance.plakalariGetir();
    final h = await DbService.instance.hatirlaticilariGetir();
    final tum = await DbService.instance.islemleriGetir();

    final bugun = DateTime.now();
    final buAyPrefix = '${bugun.year.toString().padLeft(4, '0')}-${bugun.month.toString().padLeft(2, '0')}';

    double af = 0, ao = 0, ag = 0;
    for (final k in tum) {
      if (k.tarih.startsWith(buAyPrefix)) {
        if (k.tur == 'Fatura') af += k.tutar;
        if (k.tur == 'Ödeme') ao += k.tutar;
        if (k.tur == 'Gider') ag += k.tutar;
      }
    }

    final gLabels = <String>[];
    final gF = <double>[];
    final gO = <double>[];
    final gG = <double>[];
    for (int offset = 5; offset >= 0; offset--) {
      final dt = DateTime(bugun.year, bugun.month - offset, 1);
      final pref = '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';
      double f = 0, o = 0, g = 0;
      for (final k in tum) {
        if (k.tarih.startsWith(pref)) {
          if (k.tur == 'Fatura') f += k.tutar;
          if (k.tur == 'Ödeme') o += k.tutar;
          if (k.tur == 'Gider') g += k.tutar;
        }
      }
      gLabels.add(aylarKisaTr[dt.month - 1]);
      gF.add(f);
      gO.add(o);
      gG.add(g);
    }

    if (!mounted) return;
    setState(() {
      _sirketler = s;
      _plakalar = p;
      _yaklasanlar = h.where((e) => e.kalanGun <= 15).toList();
      _sonIslemler = tum.take(5).toList();
      _ayFatura = af;
      _ayOdeme = ao;
      _ayGider = ag;
      _grafikAylar = gLabels;
      _grafikFat = gF;
      _grafikOde = gO;
      _grafikGid = gG;

      if (_seciliSirketId != null && !s.any((e) => e.id == _seciliSirketId)) _seciliSirketId = null;
      if (_seciliSirketId == null && s.isNotEmpty) _seciliSirketId = s.first.id;
      if (_seciliPlakaId != null && !p.any((e) => e.id == _seciliPlakaId)) _seciliPlakaId = null;
    });
  }

  /// Fatura, Ödeme Dekontu veya Yakıt/Bakım Fişi fotoğrafından otomatik AI okuma ve kayıt
  Future<void> _belgedenTaraVeKaydet() async {
    final picker = ImagePicker();
    ImageSource? kaynak;

    final mobil = !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
    if (mobil) {
      kaynak = await showModalBottomSheet<ImageSource>(
        context: context,
        backgroundColor: const Color(0xFF0F2140),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded, color: kGold),
                title: const Text('Kamerayla Çek', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded, color: kCyanGlow),
                title: const Text('Galeriden / Dekonttan Seç', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (kaynak == null) return;
    } else {
      kaynak = ImageSource.gallery;
    }

    final xfile = await picker.pickImage(source: kaynak, imageQuality: 85, maxWidth: 1600);
    if (xfile == null) return;

    setState(() => _taraniyor = true);
    try {
      final bytes = await xfile.readAsBytes();
      final mime = xfile.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
      final sonuc = await AiScannerService.instance.belgeyiTara(
        imageBytes: bytes,
        mimeType: mime,
        belgeTuru: _aktifTur,
      );

      // Alanları otomatik doldur
      if (sonuc.tarih != null) {
        final dt = DateTime.tryParse(sonuc.tarih!);
        if (dt != null) _seciliTarih = dt;
      }
      if (sonuc.tutar != null && sonuc.tutar! > 0) {
        _tutarCtrl.text = sonuc.tutar!.toStringAsFixed(2);
      }
      if (sonuc.aciklama.isNotEmpty) {
        _aciklamaCtrl.text = sonuc.aciklama;
      }
      if (_aktifTur == 'Gider' && sonuc.kategori != null && giderKategorileri.contains(sonuc.kategori)) {
        _seciliGiderKat = sonuc.kategori!;
      }
      if (_aktifTur != 'Gider' && sonuc.sirket != null && sonuc.sirket!.trim().isNotEmpty) {
        final s = await DbService.instance.sirketBulVeyaEkle(sonuc.sirket!);
        await _verileriYukle();
        _seciliSirketId = s.id;
      }
      if (sonuc.plaka != null && sonuc.plaka!.trim().isNotEmpty) {
        final p = await DbService.instance.plakaBulVeyaEkle(sonuc.plaka!);
        await _verileriYukle();
        _seciliPlakaId = p.id;
      }
      if (!mounted) return;
      setState(() {});

      // Kullanıcıya bulunan bilgileri gösterip tek tıkla anında kaydetmesini sağla
      final direktKaydet = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF0F2140),
          title: Row(
            children: [
              const Icon(Icons.auto_awesome, color: kGold),
              const SizedBox(width: 8),
              Text('$_aktifTur Bilgileri Okundu', style: const TextStyle(color: Colors.white, fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sonuc.sirket != null && _aktifTur != 'Gider')
                Text('Şirket: ${sonuc.sirket}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              if (_aktifTur == 'Gider')
                Text('Kategori: $_seciliGiderKat', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              Text('Tarih: ${tarihTr(tarihIso(_seciliTarih))}', style: const TextStyle(color: Colors.white70)),
              Text('Tutar: ${sonuc.tutar != null ? tutarFormatla(sonuc.tutar!) : "Bulunamadı"}',
                  style: const TextStyle(color: kEmeraldBright, fontWeight: FontWeight.w800, fontSize: 15)),
              if (sonuc.plaka != null) Text('Plaka: ${sonuc.plaka}', style: const TextStyle(color: Colors.white70)),
              if (sonuc.aciklama.isNotEmpty) Text('Açıklama: ${sonuc.aciklama}', style: const TextStyle(color: Colors.white70)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Formda Düzenle', style: TextStyle(color: Colors.white70))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kEmerald),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Onayla ve Kaydet'),
            ),
          ],
        ),
      );

      if (direktKaydet == true) {
        await _kaydet();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), duration: const Duration(seconds: 5)));
      }
    } finally {
      if (mounted) setState(() => _taraniyor = false);
    }
  }

  Future<void> _tarihSec() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _seciliTarih,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('tr', 'TR'),
    );
    if (picked != null) setState(() => _seciliTarih = picked);
  }

  Future<void> _sirketYonetDiyalogu() async {
    final yeniCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF0F2140),
          title: const Text('Şirket Listesi Yönetimi', style: TextStyle(color: Colors.white)),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: TextField(controller: yeniCtrl, style: const TextStyle(color: Colors.white), decoration: glassInputDeco('Yeni Şirket Adı'))),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: kEmerald),
                      onPressed: () async {
                        try {
                          final yeni = await DbService.instance.sirketEkle(yeniCtrl.text);
                          yeniCtrl.clear();
                          await _verileriYukle();
                          setState(() => _seciliSirketId = yeni.id);
                          setDlg(() {});
                          widget.onDataChanged();
                          SyncService.instance.senkronizeEt();
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                        }
                      },
                      child: const Text('Ekle'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _sirketler.length,
                    separatorBuilder: (_, __) => Divider(color: Colors.white.withOpacity(0.12), height: 1),
                    itemBuilder: (_, i) {
                      final s = _sirketler[i];
                      return ListTile(
                        dense: true,
                        leading: CircleAvatar(backgroundColor: s.renk, radius: 9),
                        title: Text(s.ad, style: const TextStyle(color: Colors.white)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () async {
                            await DbService.instance.sirketSil(s.id);
                            await _verileriYukle();
                            setDlg(() {});
                            widget.onDataChanged();
                            SyncService.instance.senkronizeEt();
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat', style: TextStyle(color: kGold)))],
        ),
      ),
    );
  }

  Future<void> _plakaYonetDiyalogu() async {
    final yeniCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF0F2140),
          title: const Text('Araç / Plaka Yönetimi', style: TextStyle(color: Colors.white)),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: yeniCtrl,
                        textCapitalization: TextCapitalization.characters,
                        style: const TextStyle(color: Colors.white),
                        decoration: glassInputDeco('Yeni Plaka', hint: '42 ABC 123'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: kEmerald),
                      onPressed: () async {
                        try {
                          final yeni = await DbService.instance.plakaEkle(yeniCtrl.text);
                          yeniCtrl.clear();
                          await _verileriYukle();
                          setState(() => _seciliPlakaId = yeni.id);
                          setDlg(() {});
                          widget.onDataChanged();
                          SyncService.instance.senkronizeEt();
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
                        }
                      },
                      child: const Text('Ekle'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _plakalar.length,
                    separatorBuilder: (_, __) => Divider(color: Colors.white.withOpacity(0.12), height: 1),
                    itemBuilder: (_, i) {
                      final pl = _plakalar[i];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.local_shipping_outlined, color: kEmeraldBright),
                        title: Text(pl.plaka, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () async {
                            await DbService.instance.plakaSil(pl.id);
                            await _verileriYukle();
                            setDlg(() {});
                            widget.onDataChanged();
                            SyncService.instance.senkronizeEt();
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat', style: TextStyle(color: kGold)))],
        ),
      ),
    );
  }

  Future<void> _kaydet() async {
    final tutar = tutarParse(_tutarCtrl.text);
    if (tutar == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lütfen geçerli bir tutar girin.')));
      return;
    }
    if ((_aktifTur == 'Fatura' || _aktifTur == 'Ödeme') && _seciliSirketId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Lütfen önce bir şirket ekleyin ve seçin.')));
      return;
    }
    setState(() => _kaydediliyor = true);
    try {
      await DbService.instance.islemEkle(
        tur: _aktifTur,
        kategori: _aktifTur == 'Gider' ? _seciliGiderKat : '',
        sirketId: _aktifTur == 'Gider' ? null : _seciliSirketId,
        plakaId: _seciliPlakaId,
        tarih: tarihIso(_seciliTarih),
        tutar: tutar,
        aciklama: _aciklamaCtrl.text,
      );
      _tutarCtrl.clear();
      _aciklamaCtrl.clear();
      await _verileriYukle();
      widget.onDataChanged();
      SyncService.instance.senkronizeEt();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$_aktifTur kaydedildi (${tutarFormatla(tutar)})'), backgroundColor: kEmerald),
      );
    } finally {
      if (mounted) setState(() => _kaydediliyor = false);
    }
  }

  Widget _formSutunu() {
    final bugun = DateTime.now();
    final aySonuMu = bugun.day == DateTime(bugun.year, bugun.month + 1, 0).day;
    final taraEtiket = _aktifTur == 'Fatura'
        ? '+ Fatura Görüntüsü Yükle (Otomatik Oku)'
        : (_aktifTur == 'Ödeme' ? '+ Ödeme Dekontu Yükle (Otomatik Oku)' : '+ Yakıt / Gider Fişi Yükle (Otomatik Oku)');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (aySonuMu)
          GlassCard(
            margin: const EdgeInsets.only(bottom: 10),
            tint: kEmerald,
            borderColor: kEmeraldBright,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.picture_as_pdf, color: kEmeraldBright, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('${aylarTr[bugun.month - 1]} ${bugun.year} Ay Sonu PDF Raporunuz Hazır!',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ],
            ),
          ),

        if (_yaklasanlar.isNotEmpty)
          GlassCard(
            margin: const EdgeInsets.only(bottom: 10),
            tint: kGold,
            borderColor: kGold,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.notifications_active, color: kGold, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Hatırlatma: ${_yaklasanlar.first.plakaAd ?? ""} ${_yaklasanlar.first.tur} (${_yaklasanlar.first.kalanGun <= 0 ? "Süresi Doldu!" : "${_yaklasanlar.first.kalanGun} gün kaldı"})',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),

        Row(
          children: [
            Expanded(
              child: GlassCard(
                padding: EdgeInsets.zero,
                borderRadius: 16,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _sirketYonetDiyalogu,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.business_rounded, color: kCyanGlow, size: 18),
                        const SizedBox(width: 7),
                        Text('Şirketler (${_sirketler.length})',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassCard(
                padding: EdgeInsets.zero,
                borderRadius: 16,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _plakaYonetDiyalogu,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.local_shipping_rounded, color: kGold, size: 18),
                        const SizedBox(width: 7),
                        Text('Plakalar (${_plakalar.length})',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        GlassCard(
          padding: const EdgeInsets.all(6),
          borderRadius: 18,
          child: Row(
            children: [
              _turButon('Fatura', Icons.receipt_long_rounded, kCyanGlow),
              _turButon('Ödeme', Icons.payments_rounded, kEmeraldBright),
              _turButon('Gider', Icons.local_gas_station_rounded, kGold),
            ],
          ),
        ),
        const SizedBox(height: 12),

        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _aktifTur == 'Fatura'
                        ? 'Kesilen Fatura Girişi'
                        : (_aktifTur == 'Ödeme' ? 'Alınan Ödeme Girişi' : 'Gider Girişi'),
                    style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // AI BELGE TARAMA BUTONU (+ Fatura / Dekont / Yakıt Fişi Yükle)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: kGold,
                  backgroundColor: kGold.withOpacity(0.10),
                  side: BorderSide(color: kGold.withOpacity(0.65), width: 1.2),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _taraniyor ? null : _belgedenTaraVeKaydet,
                icon: _taraniyor
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: kGold))
                    : const Icon(Icons.document_scanner_rounded, size: 19),
                label: Text(
                  _taraniyor ? 'Belge Yapay Zeka ile Okunuyor...' : taraEtiket,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                ),
              ),
              const SizedBox(height: 14),

              if (_aktifTur != 'Gider')
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _seciliSirketId,
                        dropdownColor: const Color(0xFF0F2140),
                        style: const TextStyle(color: Colors.white),
                        decoration: glassInputDeco('Şirket Seçin'),
                        items: _sirketler
                            .map((s) => DropdownMenuItem(
                                  value: s.id,
                                  child: Row(
                                    children: [
                                      CircleAvatar(backgroundColor: s.renk, radius: 6),
                                      const SizedBox(width: 8),
                                      Text(s.ad, style: const TextStyle(color: Colors.white)),
                                    ],
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) => setState(() => _seciliSirketId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      style: IconButton.styleFrom(backgroundColor: kEmerald.withOpacity(0.25), foregroundColor: kEmeraldBright),
                      onPressed: _sirketYonetDiyalogu,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                )
              else
                DropdownButtonFormField<String>(
                  value: _seciliGiderKat,
                  dropdownColor: const Color(0xFF0F2140),
                  style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Gider Kategorisi'),
                  items: giderKategorileri
                      .map((k) => DropdownMenuItem(value: k, child: Text(k, style: const TextStyle(color: Colors.white))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _seciliGiderKat = v);
                  },
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      value: _seciliPlakaId,
                      dropdownColor: const Color(0xFF0F2140),
                      style: const TextStyle(color: Colors.white),
                      decoration: glassInputDeco('Araç / Plaka (Opsiyonel)'),
                      items: [
                        const DropdownMenuItem<String?>(
                            value: null, child: Text('Plaka Seçilmedi', style: TextStyle(color: Colors.white70))),
                        ..._plakalar.map((p) => DropdownMenuItem<String?>(
                            value: p.id, child: Text(p.plaka, style: const TextStyle(color: Colors.white)))),
                      ],
                      onChanged: (v) => setState(() => _seciliPlakaId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    style: IconButton.styleFrom(backgroundColor: kCyanGlow.withOpacity(0.22), foregroundColor: kCyanGlow),
                    onPressed: _plakaYonetDiyalogu,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _tarihSec,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: glassInputDeco('Tarih', suffixIcon: const Icon(Icons.calendar_month_rounded, color: kGold)),
                  child: Text(tarihTr(tarihIso(_seciliTarih)),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _tutarCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                decoration: glassInputDeco('Tutar (₺)', hint: 'Örn: 18500 veya 18500,50', prefixIcon: Icons.currency_lira),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _aciklamaCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: glassInputDeco('Açıklama (Opsiyonel)', hint: 'Sefer notu, istasyon, parça adı vb.'),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: _kaydediliyor ? null : _kaydet,
                style: FilledButton.styleFrom(
                  backgroundColor: kEmerald,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(_kaydediliyor ? 'Kaydediliyor...' : '$_aktifTur Kaydet',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dashboardSutunu() {
    final ayAdi = aylarTr[DateTime.now().month - 1];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          childAspectRatio: 2.35,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            GlassKpiTile(label: '$ayAdi Fatura', value: tutarFormatla(_ayFatura), accent: kCyanGlow, icon: Icons.receipt_long),
            GlassKpiTile(label: '$ayAdi Ödeme', value: tutarFormatla(_ayOdeme), accent: const Color(0xFF60A5FA), icon: Icons.payments),
            GlassKpiTile(label: '$ayAdi Gider', value: tutarFormatla(_ayGider), accent: kGold, icon: Icons.local_gas_station),
            GlassKpiTile(label: '$ayAdi Net Kâr', value: tutarFormatla(_ayOdeme - _ayGider), accent: kEmeraldBright, icon: Icons.trending_up),
          ],
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Son 6 Ay Finansal Performans', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              if (_grafikAylar.isNotEmpty)
                GlassBarChart(labels: _grafikAylar, faturalar: _grafikFat, odemeler: _grafikOde, giderler: _grafikGid),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Son İşlemler', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              if (_sonIslemler.isEmpty)
                Text('Henüz kayıt girilmedi.', style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 12.5))
              else
                ..._sonIslemler.map((k) {
                  final ad = k.tur == 'Gider' ? k.kategori : (k.sirketAd ?? 'Şirket');
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Container(width: 4, height: 28, decoration: BoxDecoration(color: k.vurguRengi, borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ad, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                              Text('${tarihTr(k.tarih)} • ${k.tur}', style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 11)),
                            ],
                          ),
                        ),
                        Text(tutarFormatla(k.tutar), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 920) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: _formSutunu()),
                const SizedBox(width: 16),
                Expanded(flex: 6, child: _dashboardSutunu()),
              ],
            ),
          );
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 100),
          child: Column(children: [_formSutunu(), const SizedBox(height: 16), _dashboardSutunu()]),
        );
      },
    );
  }

  Widget _turButon(String tur, IconData icon, Color renk) {
    final secili = _aktifTur == tur;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _aktifTur = tur),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            color: secili ? renk.withOpacity(0.24) : Colors.transparent,
            border: Border.all(color: secili ? renk : Colors.transparent, width: 1.2),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: secili ? renk : Colors.white60),
              const SizedBox(width: 6),
              Text(tur, style: TextStyle(color: secili ? Colors.white : Colors.white60, fontWeight: secili ? FontWeight.w800 : FontWeight.w500, fontSize: 13.5)),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../config/app_config.dart';
import '../models/models.dart';
import '../services/ai_scanner_service.dart';
import '../services/db_service.dart';
import '../services/notification_service.dart';
import '../services/sync_service.dart';
import '../services/update_service.dart';
import '../widgets/glass_widgets.dart';

class AyarlarScreen extends StatefulWidget {
  final VoidCallback onDataChanged;
  final VoidCallback onFirmaKoduDegisti;
  const AyarlarScreen({super.key, required this.onDataChanged, required this.onFirmaKoduDegisti});

  @override
  State<AyarlarScreen> createState() => _AyarlarScreenState();
}

class _AyarlarScreenState extends State<AyarlarScreen> {
  String _firmaKodu = '';
  String _sonSync = '';
  List<Plaka> _plakalar = [];
  List<Hatirlatici> _hatirlaticilar = [];
  final _geminiKeyCtrl = TextEditingController();
  bool _calisiyor = false;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  @override
  void dispose() {
    _geminiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _yukle() async {
    final fk = (await DbService.instance.firmaKoduGetir()) ?? '';
    final ss = await SyncService.instance.sonSyncZamani();
    final pl = await DbService.instance.plakalariGetir();
    final ht = await DbService.instance.hatirlaticilariGetir();
    final gk = await AiScannerService.instance.apiKeyGetir();
    if (!mounted) return;
    setState(() {
      _firmaKodu = fk;
      _sonSync = ss;
      _plakalar = pl;
      _hatirlaticilar = ht;
      _geminiKeyCtrl.text = gk;
    });
  }

  void _qrGoster() {
    final davetLinki = '${AppConfig.webAppUrl}?kod=$_firmaKodu';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F2140),
        title: const Text('Proje QR Kodu', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: QrImageView(
                data: davetLinki,
                version: QrVersions.auto,
                size: 210,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Text(_firmaKodu, style: const TextStyle(color: kGold, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            const SizedBox(height: 6),
            Text(
              'iPhone veya Android kamerasıyla bu QR kodu okutarak doğrudan bu projeye bağlanabilirsiniz.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Share.share('FATIRA Proje Bağlantımız (Kod: $_firmaKodu):\n$davetLinki');
            },
            child: const Text('Linki Paylaş', style: TextStyle(color: kEmeraldBright)),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat', style: TextStyle(color: Colors.white70))),
        ],
      ),
    );
  }

  Future<void> _guncellemeKontrol() async {
    setState(() => _calisiyor = true);
    final info = await UpdateService.instance.kontrolEt();
    if (!mounted) return;
    setState(() => _calisiyor = false);
    if (info == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Uygulamanız güncel (v${AppConfig.appVersion}).')),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F2140),
        title: Text('Yeni Sürüm Hazır (v${info.yeniSurum})', style: const TextStyle(color: kGold)),
        content: Text(info.notlar, style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Sonra', style: TextStyle(color: Colors.white70))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kEmerald),
            onPressed: () {
              Navigator.pop(ctx);
              UpdateService.instance.guncellemeSayfasiniAc(info.indirmeUrl);
            },
            child: const Text('İndir'),
          ),
        ],
      ),
    );
  }

  Future<void> _hatirlaticiEkleDiyalogu() async {
    String tur = hatirlaticiTurleri.first;
    String? plakaId = _plakalar.isNotEmpty ? _plakalar.first.id : null;
    DateTime bitis = DateTime.now().add(const Duration(days: 30));
    final baslikCtrl = TextEditingController();
    final notCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF0F2140),
          title: const Text('Yeni Hatırlatıcı Ekle', style: TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: tur, dropdownColor: const Color(0xFF0F2140), style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Hatırlatıcı Türü'),
                  items: hatirlaticiTurleri.map((t) => DropdownMenuItem(value: t, child: Text(t, style: const TextStyle(color: Colors.white)))).toList(),
                  onChanged: (v) { if (v != null) setDlg(() => tur = v); },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: plakaId, dropdownColor: const Color(0xFF0F2140), style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Araç / Plaka (Opsiyonel)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Genel', style: TextStyle(color: Colors.white70))),
                    ..._plakalar.map((p) => DropdownMenuItem<String?>(value: p.id, child: Text(p.plaka, style: const TextStyle(color: Colors.white)))),
                  ],
                  onChanged: (v) => setDlg(() => plakaId = v),
                ),
                const SizedBox(height: 10),
                TextField(controller: baslikCtrl, style: const TextStyle(color: Colors.white), decoration: glassInputDeco('Başlık', hint: 'Örn: Kasko Yenileme')),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: bitis, firstDate: DateTime(2024), lastDate: DateTime(2035), locale: const Locale('tr', 'TR'));
                    if (picked != null) setDlg(() => bitis = picked);
                  },
                  child: InputDecorator(
                    decoration: glassInputDeco('Bitiş Tarihi', suffixIcon: const Icon(Icons.calendar_month, color: kGold)),
                    child: Text(tarihTr(tarihIso(bitis)), style: const TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(controller: notCtrl, style: const TextStyle(color: Colors.white), decoration: glassInputDeco('Notlar (Opsiyonel)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal', style: TextStyle(color: Colors.white70))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kEmerald),
              onPressed: () async {
                final b = baslikCtrl.text.trim().isEmpty ? tur : baslikCtrl.text.trim();
                await DbService.instance.hatirlaticiEkle(plakaId: plakaId, baslik: b, tur: tur, bitisTarihi: tarihIso(bitis), notlar: notCtrl.text);
                await NotificationService.instance.tumBildirimleriPlanla();
                SyncService.instance.senkronizeEt();
                if (ctx.mounted) Navigator.pop(ctx);
                await _yukle();
                widget.onDataChanged();
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Proje Kodu + QR Kod + Eşitleme
              GlassCard(
                tint: kEmerald,
                borderColor: kEmeraldBright,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Proje / Firma Kodu & QR Paylaşım', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.25),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: kGold.withOpacity(0.6)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.vpn_key_rounded, color: kGold),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(_firmaKodu, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: 1.3)),
                          ),
                          IconButton(tooltip: 'QR Göster', icon: const Icon(Icons.qr_code_2_rounded, color: kGold), onPressed: _qrGoster),
                          IconButton(
                            tooltip: 'Kopyala',
                            icon: const Icon(Icons.copy, color: Colors.white),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: _firmaKodu));
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Proje Kodu kopyalandı!')));
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('Son Senkronizasyon: $_sonSync', style: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 12)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(backgroundColor: kEmerald),
                            onPressed: _calisiyor
                                ? null
                                : () async {
                                    setState(() => _calisiyor = true);
                                    final msg = await SyncService.instance.senkronizeEt();
                                    await _yukle();
                                    widget.onDataChanged();
                                    if (!mounted) return;
                                    setState(() => _calisiyor = false);
                                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                                  },
                            icon: const Icon(Icons.sync),
                            label: Text(_calisiyor ? 'Eşitleniyor...' : 'Şimdi Eşitle'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: BorderSide(color: Colors.white.withOpacity(0.35))),
                          onPressed: widget.onFirmaKoduDegisti,
                          child: const Text('Kod Değiştir'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. AI Fatura / Dekont / Fiş Okuma Anahtarı
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Akıllı Belge Tarama (AI — Ücretsiz Gemini API)', style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                      'Fatura, ödeme dekontu ve yakıt fişlerinden otomatik tutar/tarih/şirket okuma için aistudio.google.com adresinden ücretsiz alacağınız anahtarı girin.',
                      style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _geminiKeyCtrl,
                            obscureText: true,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: glassInputDeco('Gemini API Anahtarı', hint: 'AIzaSy...'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: kGold, foregroundColor: kDeepNavy),
                          onPressed: () async {
                            await AiScannerService.instance.apiKeyKaydet(_geminiKeyCtrl.text);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('AI Tarama anahtarı kaydedildi!')));
                          },
                          child: const Text('Kaydet', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 3. Sigorta / Kasko / Muayene Hatırlatıcıları
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(child: Text('Sigorta / Kasko / Muayene Hatırlatıcıları', style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800))),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(backgroundColor: kCyanGlow, foregroundColor: kDeepNavy),
                          onPressed: _hatirlaticiEkleDiyalogu,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Ekle', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_hatirlaticilar.isEmpty)
                      Text('Henüz hatırlatıcı eklenmedi.', style: TextStyle(color: Colors.white.withOpacity(0.6)))
                    else
                      ..._hatirlaticilar.map((h) {
                        final kg = h.kalanGun;
                        final clr = kg <= 3 ? Colors.redAccent : (kg <= 15 ? kGold : kEmeraldBright);
                        return ListTile(
                          dense: true, contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.event_available, color: clr),
                          title: Text('${h.plakaAd != null ? "${h.plakaAd} • " : ""}${h.baslik}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          subtitle: Text('${h.tur} • Bitiş: ${tarihTr(h.bitisTarihi)} (${kg <= 0 ? "Süresi Doldu" : "$kg gün kaldı"})', style: TextStyle(color: clr, fontSize: 12)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            onPressed: () async {
                              await DbService.instance.hatirlaticiSil(h.id);
                              await NotificationService.instance.tumBildirimleriPlanla();
                              SyncService.instance.senkronizeEt();
                              await _yukle();
                              widget.onDataChanged();
                            },
                          ),
                        );
                      }),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 4. Sürüm & Otomatik Güncelleme + Bildirim Testi
              GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.system_update_alt_rounded, color: kCyanGlow),
                      title: const Text('Uygulama Sürümü: v${AppConfig.appVersion}', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      subtitle: Text('Yeni sürüm çıktığında otomatik uyarır', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
                      trailing: TextButton(
                        onPressed: _calisiyor ? null : _guncellemeKontrol,
                        child: const Text('Kontrol Et', style: TextStyle(color: kCyanGlow, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    if (isAndroid) ...[
                      Divider(color: Colors.white.withOpacity(0.12), height: 1),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.notifications_active_rounded, color: kEmeraldBright),
                        title: const Text('Otomatik Bildirimler Aktif', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text('Ay sonu 12:00 • 31 Aralık 12:00 • Sigorta/Muayene', style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 12)),
                        trailing: TextButton(
                          onPressed: () => NotificationService.instance.testBildirimiGonder(),
                          child: const Text('Test Et', style: TextStyle(color: kEmeraldBright, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

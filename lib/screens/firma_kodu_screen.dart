import 'dart:math';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../widgets/glass_widgets.dart';

class FirmaKoduScreen extends StatefulWidget {
  final VoidCallback onTamamlandi;
  const FirmaKoduScreen({super.key, required this.onTamamlandi});

  @override
  State<FirmaKoduScreen> createState() => _FirmaKoduScreenState();
}

class _FirmaKoduScreenState extends State<FirmaKoduScreen> {
  final _kodCtrl = TextEditingController();
  bool _yukleniyor = false;

  @override
  void dispose() {
    _kodCtrl.dispose();
    super.dispose();
  }

  String _rastgeleKodUret() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final p1 = List.generate(4, (_) => chars[rnd.nextInt(chars.length)]).join();
    final p2 = List.generate(2, (_) => chars[rnd.nextInt(chars.length)]).join();
    return 'FATIRA-$p1$p2';
  }

  Future<void> _yeniFirmaOlustur() async {
    setState(() => _yukleniyor = true);
    final yeniKod = _rastgeleKodUret();
    await DbService.instance.firmaKoduKaydet(yeniKod);
    await SyncService.instance.senkronizeEt();
    if (!mounted) return;
    setState(() => _yukleniyor = false);
    widget.onTamamlandi();
  }

  Future<void> _mevcutKodlaGir() async {
    final kod = _kodCtrl.text.trim().toUpperCase();
    if (kod.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen en az 4 karakterli geçerli bir Proje / Firma Kodu girin.')),
      );
      return;
    }
    setState(() => _yukleniyor = true);
    await DbService.instance.firmaKoduKaydet(kod);
    await SyncService.instance.senkronizeEt();
    if (!mounted) return;
    setState(() => _yukleniyor = false);
    widget.onTamamlandi();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LiquidGlassBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset('assets/icon/fatira_full_logo.png', width: 108, height: 108, fit: BoxFit.cover),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Taşıma Finans & Filo Takip Sistemi',
                      style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 13.5),
                    ),
                    const SizedBox(height: 24),
                    GlassCard(
                      tint: kEmerald,
                      borderColor: kEmeraldBright,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('İlk Kez Kullanıyorum',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          Text(
                            'Sana özel benzersiz bir Proje / Firma Kodu ve QR kod oluşturulur. Aynı kodu giren telefon, iPhone ve PC anında senkronize olur.',
                            style: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 12.5),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: kEmerald,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _yukleniyor ? null : _yeniFirmaOlustur,
                            icon: const Icon(Icons.auto_awesome),
                            label: Text(
                              _yukleniyor ? 'Hazırlanıyor...' : 'Yeni Proje Kodu Oluştur ve Başla',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Mevcut Proje / Firma Kodum Var',
                              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          Text(
                            'Sana verilen kodu yaz (veya QR kodu telefon kamerasıyla okut) — tüm kayıtların anında açılsın.',
                            style: TextStyle(color: Colors.white.withOpacity(0.75), fontSize: 12.5),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _kodCtrl,
                            textCapitalization: TextCapitalization.characters,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                            decoration: glassInputDeco('Proje / Firma Kodu', hint: 'Örn: FATIRA-KONYA26', prefixIcon: Icons.vpn_key_outlined),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(color: Colors.white.withOpacity(0.35)),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _yukleniyor ? null : _mevcutKodlaGir,
                            icon: const Icon(Icons.login),
                            label: const Text('Kod ile Bağlan', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

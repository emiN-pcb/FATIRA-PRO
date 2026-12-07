import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'models/models.dart';
import 'screens/ayarlar_screen.dart';
import 'screens/firma_kodu_screen.dart';
import 'screens/giris_screen.dart';
import 'screens/kayitlar_screen.dart';
import 'screens/raporlar_screen.dart';
import 'services/db_service.dart';
import 'services/notification_service.dart';
import 'services/sync_service.dart';
import 'services/update_service.dart';
import 'widgets/glass_widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await initializeDateFormatting('tr_TR', null);
  } catch (_) {}

  // Web/QR bağlantısı (?kod=FATIRA-XXXX) ile açıldıysa kodu otomatik kaydet
  if (kIsWeb) {
    final kodParam = Uri.base.queryParameters['kod'];
    if (kodParam != null && kodParam.trim().length >= 4) {
      await DbService.instance.firmaKoduKaydet(kodParam);
    }
  }

  runApp(const FatiraApp());

  Future.microtask(() async {
    try {
      await DbService.instance.init();
    } catch (_) {}
    try {
      await NotificationService.instance.init();
    } catch (_) {}
  });
}

class FatiraApp extends StatelessWidget {
  const FatiraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FATIRA',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kEmerald,
          brightness: Brightness.dark,
          primary: kEmerald,
          secondary: kGold,
        ),
        scaffoldBackgroundColor: kDeepNavy,
      ),
      home: const BaslangicYonlendirici(),
    );
  }
}

class BaslangicYonlendirici extends StatefulWidget {
  const BaslangicYonlendirici({super.key});

  @override
  State<BaslangicYonlendirici> createState() => _BaslangicYonlendiriciState();
}

class _BaslangicYonlendiriciState extends State<BaslangicYonlendirici> {
  String? _firmaKodu;
  bool _yuklendi = false;

  @override
  void initState() {
    super.initState();
    _kontrol();
  }

  Future<void> _kontrol() async {
    await DbService.instance.init();
    final fk = await DbService.instance.firmaKoduGetir();
    if (!mounted) return;
    setState(() {
      _firmaKodu = fk;
      _yuklendi = true;
    });
    if (fk != null && fk.isNotEmpty) {
      SyncService.instance.senkronizeEt();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget hedef;
    if (!_yuklendi) {
      hedef = const Scaffold(
        key: ValueKey('loading'),
        body: LiquidGlassBackground(child: Center(child: CircularProgressIndicator(color: kGold))),
      );
    } else if (_firmaKodu == null || _firmaKodu!.isEmpty) {
      hedef = FirmaKoduScreen(key: const ValueKey('kod'), onTamamlandi: _kontrol);
    } else {
      hedef = AnaKabuk(
        key: ValueKey('ana_${_firmaKodu!}'),
        firmaKodu: _firmaKodu!,
        onFirmaKoduDegistir: () => setState(() => _firmaKodu = null),
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
      child: hedef,
    );
  }
}

class AnaKabuk extends StatefulWidget {
  final String firmaKodu;
  final VoidCallback onFirmaKoduDegistir;
  const AnaKabuk({super.key, required this.firmaKodu, required this.onFirmaKoduDegistir});

  @override
  State<AnaKabuk> createState() => _AnaKabukState();
}

class _AnaKabukState extends State<AnaKabuk> {
  int _secili = 0;
  int _refreshTrigger = 0;
  GuncellemeBilgisi? _yeniSurum;

  @override
  void initState() {
    super.initState();
    _guncellemeBak();
  }

  Future<void> _guncellemeBak() async {
    if (kIsWeb) return;
    final info = await UpdateService.instance.kontrolEt();
    if (mounted && info != null) {
      setState(() => _yeniSurum = info);
    }
  }

  void _veriDegisti() => setState(() => _refreshTrigger++);

  @override
  Widget build(BuildContext context) {
    final ekranlar = [
      GirisScreen(refreshTrigger: _refreshTrigger, onDataChanged: _veriDegisti),
      KayitlarScreen(refreshTrigger: _refreshTrigger, onDataChanged: _veriDegisti),
      RaporlarScreen(refreshTrigger: _refreshTrigger),
      AyarlarScreen(onDataChanged: _veriDegisti, onFirmaKoduDegisti: widget.onFirmaKoduDegistir),
    ];

    final genisEkran = MediaQuery.of(context).size.width >= 860;

    return Scaffold(
      extendBody: true,
      body: LiquidGlassBackground(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // Üst Çubuk (Windows'ta yazısız sadece altın-beyaz F ikonu; mobilde ikon + FATIRA)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: GlassCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  borderRadius: 18,
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset('assets/icon/fatira_icon.png', width: genisEkran ? 36 : 32, height: genisEkran ? 36 : 32, fit: BoxFit.cover),
                      ),
                      if (!genisEkran) ...[
                        const SizedBox(width: 10),
                        const FatiraLogoText(fontSize: 19),
                      ],
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: kGold.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: kGold.withOpacity(0.5)),
                        ),
                        child: Text(widget.firmaKodu, style: const TextStyle(color: kGold, fontSize: 11.5, fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Bulutla Eşitle',
                        icon: const Icon(Icons.sync_rounded, color: Colors.white),
                        onPressed: () async {
                          final msg = await SyncService.instance.senkronizeEt();
                          _veriDegisti();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Otomatik Güncelleme Bildirim Bandı
              if (_yeniSurum != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: GlassCard(
                    tint: kGold,
                    borderColor: kGold,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    borderRadius: 14,
                    child: Row(
                      children: [
                        const Icon(Icons.system_update_alt, color: kGold, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('Yeni FATIRA sürümü hazır (v${_yeniSurum!.yeniSurum})!',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                        TextButton(
                          onPressed: () => UpdateService.instance.guncellemeSayfasiniAc(_yeniSurum!.indirmeUrl),
                          child: const Text('İndir', style: TextStyle(color: kGold, fontWeight: FontWeight.w900)),
                        ),
                      ],
                    ),
                  ),
                ),

              Expanded(
                child: genisEkran
                    ? Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 6, 4, 16),
                            child: GlassCard(
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                              borderRadius: 22,
                              child: NavigationRail(
                                backgroundColor: Colors.transparent,
                                selectedIndex: _secili,
                                onDestinationSelected: (i) => setState(() => _secili = i),
                                labelType: NavigationRailLabelType.all,
                                indicatorColor: kGold.withOpacity(0.24),
                                destinations: const [
                                  NavigationRailDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard, color: kGold), label: Text('Panel')),
                                  NavigationRailDestination(icon: Icon(Icons.list_alt_outlined), selectedIcon: Icon(Icons.list_alt, color: kGold), label: Text('Kayıtlar')),
                                  NavigationRailDestination(icon: Icon(Icons.assessment_outlined), selectedIcon: Icon(Icons.assessment, color: kGold), label: Text('Raporlar')),
                                  NavigationRailDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings, color: kGold), label: Text('Ayarlar')),
                                ],
                              ),
                            ),
                          ),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 190),
                              transitionBuilder: (child, anim) => FadeTransition(
                                opacity: anim,
                                child: SlideTransition(
                                  position: Tween<Offset>(begin: const Offset(0.02, 0), end: Offset.zero).animate(anim),
                                  child: child,
                                ),
                              ),
                              child: KeyedSubtree(key: ValueKey('pc_$_secili'), child: ekranlar[_secili]),
                            ),
                          ),
                        ],
                      )
                    : AnimatedSwitcher(
                        duration: const Duration(milliseconds: 190),
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: SlideTransition(
                            position: Tween<Offset>(begin: const Offset(0, 0.02), end: Offset.zero).animate(anim),
                            child: child,
                          ),
                        ),
                        child: KeyedSubtree(key: ValueKey('mob_$_secili'), child: ekranlar[_secili]),
                      ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: genisEkran
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Container(
                      height: 62,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A1931).withOpacity(0.82),
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(color: Colors.white.withOpacity(0.22), width: 1.0),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _navItem(0, Icons.dashboard_outlined, Icons.dashboard, 'Panel'),
                          _navItem(1, Icons.list_alt_outlined, Icons.list_alt, 'Kayıtlar'),
                          _navItem(2, Icons.assessment_outlined, Icons.assessment, 'Raporlar'),
                          _navItem(3, Icons.settings_outlined, Icons.settings, 'Ayarlar'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _navItem(int idx, IconData icon, IconData activeIcon, String label) {
    final secili = _secili == idx;
    return GestureDetector(
      onTap: () => setState(() => _secili = idx),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: secili ? kGold.withOpacity(0.22) : Colors.transparent, borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(secili ? activeIcon : icon, color: secili ? kGold : Colors.white60, size: 22),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: secili ? Colors.white : Colors.white60, fontSize: 10.5, fontWeight: secili ? FontWeight.w800 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}

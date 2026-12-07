import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/db_service.dart';
import '../services/report_service.dart';
import '../widgets/glass_widgets.dart';

class RaporlarScreen extends StatefulWidget {
  final int refreshTrigger;
  const RaporlarScreen({super.key, required this.refreshTrigger});

  @override
  State<RaporlarScreen> createState() => _RaporlarScreenState();
}

class _RaporlarScreenState extends State<RaporlarScreen> {
  String _mod = 'aylik';
  int _yil = DateTime.now().year;
  int _ay = DateTime.now().month;
  List<IslemKaydi> _kayitlar = [];
  List<Sirket> _sirketler = [];
  bool _calisiyor = false;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  @override
  void didUpdateWidget(covariant RaporlarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) _yukle();
  }

  Future<void> _yukle() async {
    final s = await DbService.instance.sirketleriGetir();
    final k = _mod == 'aylik'
        ? await DbService.instance.islemleriGetir(yil: _yil, ay: _ay)
        : await DbService.instance.islemleriGetir(yil: _yil);
    if (!mounted) return;
    setState(() {
      _sirketler = s;
      _kayitlar = k;
    });
  }

  Future<void> _pdfPaylas() async {
    setState(() => _calisiyor = true);
    try {
      if (_mod == 'aylik') {
        await ReportService.instance.aylikPdfPaylas(_yil, _ay);
      } else {
        await ReportService.instance.yillikPdfPaylas(_yil);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF hatası: $e')));
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  Future<void> _excelPaylas() async {
    setState(() => _calisiyor = true);
    try {
      if (_mod == 'aylik') {
        await ReportService.instance.aylikExcelPaylas(_yil, _ay);
      } else {
        await ReportService.instance.yillikExcelPaylas(_yil);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Excel hatası: $e')));
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  Future<void> _sirketEkstresiPaylas(String sirketAd) async {
    final match = _sirketler.where((s) => s.ad == sirketAd).toList();
    if (match.isEmpty) return;
    setState(() => _calisiyor = true);
    try {
      await ReportService.instance.sirketEkstresiPdfPaylas(match.first);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ekstre hatası: $e')));
    } finally {
      if (mounted) setState(() => _calisiyor = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fMap = <String, double>{};
    final oMap = <String, double>{};
    final gKatMap = <String, double>{};
    final plakaGelir = <String, double>{};
    final plakaGider = <String, double>{};
    final ayF = List<double>.filled(12, 0), ayO = List<double>.filled(12, 0), ayG = List<double>.filled(12, 0);

    for (final k in _kayitlar) {
      final m = (int.tryParse(k.tarih.substring(5, 7)) ?? 1) - 1;
      if (k.tur == 'Fatura') {
        fMap[k.sirketAd ?? 'Bilinmeyen'] = (fMap[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
        if (m >= 0 && m < 12) ayF[m] += k.tutar;
        if (k.plakaAd != null) plakaGelir[k.plakaAd!] = (plakaGelir[k.plakaAd!] ?? 0) + k.tutar;
      } else if (k.tur == 'Ödeme') {
        oMap[k.sirketAd ?? 'Bilinmeyen'] = (oMap[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
        if (m >= 0 && m < 12) ayO[m] += k.tutar;
      } else if (k.tur == 'Gider') {
        final kat = k.kategori.isEmpty ? 'Yakıt Gideri' : k.kategori;
        gKatMap[kat] = (gKatMap[kat] ?? 0) + k.tutar;
        if (m >= 0 && m < 12) ayG[m] += k.tutar;
        if (k.plakaAd != null) plakaGider[k.plakaAd!] = (plakaGider[k.plakaAd!] ?? 0) + k.tutar;
      }
    }

    final topF = fMap.values.fold(0.0, (a, b) => a + b);
    final topO = oMap.values.fold(0.0, (a, b) => a + b);
    final topG = gKatMap.values.fold(0.0, (a, b) => a + b);
    final sirketler = ({...fMap.keys, ...oMap.keys}).toList()..sort();
    final plakalar = ({...plakaGelir.keys, ...plakaGider.keys}).toList()..sort();
    final yillar = [for (int y = DateTime.now().year - 4; y <= DateTime.now().year + 2; y++) y];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GlassCard(
            padding: const EdgeInsets.all(12),
            borderRadius: 18,
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ChoiceChip(
                      label: const Text('Aylık'), selected: _mod == 'aylik', selectedColor: kEmerald,
                      labelStyle: TextStyle(color: _mod == 'aylik' ? Colors.white : Colors.white70, fontWeight: FontWeight.bold),
                      onSelected: (_) { setState(() => _mod = 'aylik'); _yukle(); },
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('Yıllık'), selected: _mod == 'yillik', selectedColor: kEmerald,
                      labelStyle: TextStyle(color: _mod == 'yillik' ? Colors.white : Colors.white70, fontWeight: FontWeight.bold),
                      onSelected: (_) { setState(() => _mod = 'yillik'); _yukle(); },
                    ),
                  ],
                ),
                if (_mod == 'aylik')
                  SizedBox(
                    width: 118,
                    child: DropdownButtonFormField<int>(
                      value: _ay, isDense: true, dropdownColor: const Color(0xFF0F2140),
                      style: const TextStyle(color: Colors.white, fontSize: 13), decoration: glassInputDeco('Ay'),
                      items: [for (int m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(aylarTr[m - 1]))],
                      onChanged: (v) { if (v != null) { setState(() => _ay = v); _yukle(); } },
                    ),
                  ),
                SizedBox(
                  width: 92,
                  child: DropdownButtonFormField<int>(
                    value: _yil, isDense: true, dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white, fontSize: 13), decoration: glassInputDeco('Yıl'),
                    items: yillar.map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                    onChanged: (v) { if (v != null) { setState(() => _yil = v); _yukle(); } },
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                  onPressed: _calisiyor ? null : _pdfPaylas,
                  icon: const Icon(Icons.picture_as_pdf, size: 18),
                  label: const Text('PDF Paylaş'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: kEmerald),
                  onPressed: _calisiyor ? null : _excelPaylas,
                  icon: const Icon(Icons.table_view, size: 18),
                  label: const Text('Renkli Excel'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth > 680 ? 4 : 2;
              return GridView.count(
                shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: cols, childAspectRatio: cols == 4 ? 2.1 : 1.85,
                mainAxisSpacing: 8, crossAxisSpacing: 8,
                children: [
                  GlassKpiTile(label: 'Kesilen Fatura', value: tutarFormatla(topF), accent: kCyanGlow, icon: Icons.receipt_long),
                  GlassKpiTile(label: 'Alınan Ödeme', value: tutarFormatla(topO), accent: const Color(0xFF60A5FA), icon: Icons.payments),
                  GlassKpiTile(label: 'Toplam Gider', value: tutarFormatla(topG), accent: kGold, icon: Icons.local_gas_station),
                  GlassKpiTile(label: 'Kalan Net Para', value: tutarFormatla(topO - topG), accent: kEmeraldBright, icon: Icons.account_balance_wallet),
                ],
              );
            },
          ),
          const SizedBox(height: 12),

          if (_mod == 'yillik') ...[
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$_yil — 12 Aylık Grafik', style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  GlassBarChart(labels: aylarKisaTr, faturalar: ayF, odemeler: ayO, giderler: ayG),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Şirket Hesap Özeti & Tek Firma Ekstresi', style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                if (sirketler.isEmpty)
                  Text('Bu dönemde şirket hareketi yok.', style: TextStyle(color: Colors.white.withOpacity(0.65)))
                else
                  ...sirketler.map((s) {
                    final fv = fMap[s] ?? 0, ov = oMap[s] ?? 0, bk = fv - ov;
                    final clr = bk > 0.005 ? Colors.redAccent : (bk < -0.005 ? kEmeraldBright : kCyanGlow);
                    final durum = bk > 0.005 ? 'Alacak' : (bk < -0.005 ? 'Fazla Ödeme' : 'Kapandı');
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: Colors.white.withOpacity(0.06), borderRadius: BorderRadius.circular(14)),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                Text('Fatura: ${tutarFormatla(fv)} • Ödeme: ${tutarFormatla(ov)}', style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 11.5)),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(tutarFormatla(bk), style: TextStyle(color: clr, fontWeight: FontWeight.w800, fontSize: 13.5)),
                              Text(durum, style: TextStyle(color: clr, fontSize: 11, fontWeight: FontWeight.w600)),
                            ],
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: '$s Ekstresi (PDF)',
                            style: IconButton.styleFrom(backgroundColor: Colors.redAccent.withOpacity(0.18)),
                            icon: const Icon(Icons.picture_as_pdf, color: Colors.redAccent, size: 19),
                            onPressed: _calisiyor ? null : () => _sirketEkstresiPaylas(s),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 12),

          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Araç / Plaka Bazlı Gider & Kârlılık Özeti', style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (plakalar.isEmpty)
                  Text('Plakaya bağlı kayıt girildiğinde araç bazlı kâr burada görünür.', style: TextStyle(color: Colors.white.withOpacity(0.65), fontSize: 12.5))
                else
                  ...plakalar.map((pl) {
                    final gel = plakaGelir[pl] ?? 0, gid = plakaGider[pl] ?? 0, kar = gel - gid;
                    return ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.local_shipping_rounded, color: kGold),
                      title: Text(pl, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      subtitle: Text('Fatura: ${tutarFormatla(gel)} • Gider: ${tutarFormatla(gid)}', style: TextStyle(color: Colors.white.withOpacity(0.72), fontSize: 12)),
                      trailing: Text(tutarFormatla(kar), style: TextStyle(color: kar >= 0 ? kEmeraldBright : Colors.redAccent, fontWeight: FontWeight.w800, fontSize: 14)),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 12),

          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Gider Kategorileri Dağılımı', style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                if (gKatMap.isEmpty)
                  Text('Bu dönemde gider kaydı yok.', style: TextStyle(color: Colors.white.withOpacity(0.65)))
                else
                  ...gKatMap.entries.map((e) => ListTile(
                        dense: true, contentPadding: EdgeInsets.zero,
                        title: Text(e.key, style: const TextStyle(color: Colors.white)),
                        trailing: Text(tutarFormatla(e.value), style: const TextStyle(color: kGold, fontWeight: FontWeight.bold)),
                      )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

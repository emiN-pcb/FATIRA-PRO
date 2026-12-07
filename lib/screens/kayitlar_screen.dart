import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/db_service.dart';
import '../services/sync_service.dart';
import '../widgets/glass_widgets.dart';

class KayitlarScreen extends StatefulWidget {
  final int refreshTrigger;
  final VoidCallback onDataChanged;
  const KayitlarScreen({super.key, required this.refreshTrigger, required this.onDataChanged});

  @override
  State<KayitlarScreen> createState() => _KayitlarScreenState();
}

class _KayitlarScreenState extends State<KayitlarScreen> {
  List<IslemKaydi> _kayitlar = [];
  List<Sirket> _sirketler = [];
  List<Plaka> _plakalar = [];

  String _turFiltre = 'Tümü';
  String? _sirketFiltre;
  String? _plakaFiltre;
  int? _ayFiltre = DateTime.now().month;
  int? _yilFiltre = DateTime.now().year;

  @override
  void initState() {
    super.initState();
    _yukle();
  }

  @override
  void didUpdateWidget(covariant KayitlarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTrigger != widget.refreshTrigger) _yukle();
  }

  Future<void> _yukle() async {
    final s = await DbService.instance.sirketleriGetir();
    final p = await DbService.instance.plakalariGetir();
    final k = await DbService.instance.islemleriGetir(
      turFiltre: _turFiltre,
      sirketIdFiltre: _sirketFiltre,
      plakaIdFiltre: _plakaFiltre,
      yil: _yilFiltre,
      ay: _ayFiltre,
    );
    if (!mounted) return;
    setState(() {
      _sirketler = s;
      _plakalar = p;
      _kayitlar = k;
    });
  }

  Future<void> _duzenle(IslemKaydi k) async {
    String? sirketId = k.sirketId;
    String? plakaId = k.plakaId;
    String kategori = k.kategori.isEmpty ? giderKategorileri.first : k.kategori;
    DateTime tarih = DateTime.tryParse(k.tarih) ?? DateTime.now();
    final tutarCtrl = TextEditingController(text: k.tutar.toStringAsFixed(2));
    final acikCtrl = TextEditingController(text: k.aciklama);

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: const Color(0xFF0F2140),
          title: Text('${k.tur} Kaydını Düzenle', style: const TextStyle(color: Colors.white)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (k.tur != 'Gider')
                  DropdownButtonFormField<String>(
                    value: _sirketler.any((e) => e.id == sirketId) ? sirketId : null,
                    dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white),
                    decoration: glassInputDeco('Şirket'),
                    items: _sirketler.map((s) => DropdownMenuItem(value: s.id, child: Text(s.ad, style: const TextStyle(color: Colors.white)))).toList(),
                    onChanged: (v) => setDlg(() => sirketId = v),
                  )
                else
                  DropdownButtonFormField<String>(
                    value: giderKategorileri.contains(kategori) ? kategori : giderKategorileri.first,
                    dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white),
                    decoration: glassInputDeco('Gider Kategorisi'),
                    items: giderKategorileri.map((g) => DropdownMenuItem(value: g, child: Text(g, style: const TextStyle(color: Colors.white)))).toList(),
                    onChanged: (v) {
                      if (v != null) setDlg(() => kategori = v);
                    },
                  ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  value: _plakalar.any((e) => e.id == plakaId) ? plakaId : null,
                  dropdownColor: const Color(0xFF0F2140),
                  style: const TextStyle(color: Colors.white),
                  decoration: glassInputDeco('Plaka'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Plaka Yok', style: TextStyle(color: Colors.white70))),
                    ..._plakalar.map((p) => DropdownMenuItem<String?>(value: p.id, child: Text(p.plaka, style: const TextStyle(color: Colors.white)))),
                  ],
                  onChanged: (v) => setDlg(() => plakaId = v),
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(context: ctx, initialDate: tarih, firstDate: DateTime(2020), lastDate: DateTime(2035), locale: const Locale('tr', 'TR'));
                    if (picked != null) setDlg(() => tarih = picked);
                  },
                  child: InputDecorator(
                    decoration: glassInputDeco('Tarih', suffixIcon: const Icon(Icons.calendar_month, color: kGold)),
                    child: Text(tarihTr(tarihIso(tarih)), style: const TextStyle(color: Colors.white)),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(controller: tutarCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), style: const TextStyle(color: Colors.white), decoration: glassInputDeco('Tutar (₺)')),
                const SizedBox(height: 10),
                TextField(controller: acikCtrl, style: const TextStyle(color: Colors.white), decoration: glassInputDeco('Açıklama')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('İptal', style: TextStyle(color: Colors.white70))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: kEmerald),
              onPressed: () async {
                final yeniTutar = tutarParse(tutarCtrl.text);
                if (yeniTutar == null) return;
                await DbService.instance.islemGuncelle(
                  id: k.id, tur: k.tur, kategori: k.tur == 'Gider' ? kategori : '',
                  sirketId: k.tur == 'Gider' ? null : sirketId, plakaId: plakaId,
                  tarih: tarihIso(tarih), tutar: yeniTutar, aciklama: acikCtrl.text,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                await _yukle();
                widget.onDataChanged();
                SyncService.instance.senkronizeEt();
              },
              child: const Text('Güncelle'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sil(IslemKaydi k) async {
    final onay = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F2140),
        title: const Text('Kaydı Sil', style: TextStyle(color: Colors.white)),
        content: Text('${tarihTr(k.tarih)} tarihli ${tutarFormatla(k.tutar)} kaydını silmek istiyor musunuz?', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('İptal', style: TextStyle(color: Colors.white70))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.redAccent), onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (onay == true) {
      await DbService.instance.islemSil(k.id);
      await _yukle();
      widget.onDataChanged();
      SyncService.instance.senkronizeEt();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bugun = DateTime.now();
    final yillar = [for (int y = bugun.year - 4; y <= bugun.year + 2; y++) y];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: GlassCard(
            padding: const EdgeInsets.all(10),
            borderRadius: 18,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SizedBox(
                  width: 105,
                  child: DropdownButtonFormField<String>(
                    value: _turFiltre, isDense: true, dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5), decoration: glassInputDeco('Tür'),
                    items: const ['Tümü', 'Fatura', 'Ödeme', 'Gider'].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                    onChanged: (v) { setState(() => _turFiltre = v ?? 'Tümü'); _yukle(); },
                  ),
                ),
                SizedBox(
                  width: 140,
                  child: DropdownButtonFormField<String?>(
                    value: _sirketFiltre, isDense: true, dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5), decoration: glassInputDeco('Şirket'),
                    items: [const DropdownMenuItem<String?>(value: null, child: Text('Tümü')), ..._sirketler.map((s) => DropdownMenuItem<String?>(value: s.id, child: Text(s.ad, overflow: TextOverflow.ellipsis)))],
                    onChanged: (v) { setState(() => _sirketFiltre = v); _yukle(); },
                  ),
                ),
                SizedBox(
                  width: 118,
                  child: DropdownButtonFormField<String?>(
                    value: _plakaFiltre, isDense: true, dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5), decoration: glassInputDeco('Plaka'),
                    items: [const DropdownMenuItem<String?>(value: null, child: Text('Tümü')), ..._plakalar.map((p) => DropdownMenuItem<String?>(value: p.id, child: Text(p.plaka)))],
                    onChanged: (v) { setState(() => _plakaFiltre = v); _yukle(); },
                  ),
                ),
                SizedBox(
                  width: 108,
                  child: DropdownButtonFormField<int?>(
                    value: _ayFiltre, isDense: true, dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5), decoration: glassInputDeco('Ay'),
                    items: [const DropdownMenuItem<int?>(value: null, child: Text('Tüm Aylar')), for (int m = 1; m <= 12; m++) DropdownMenuItem<int?>(value: m, child: Text(aylarTr[m - 1]))],
                    onChanged: (v) { setState(() => _ayFiltre = v); _yukle(); },
                  ),
                ),
                SizedBox(
                  width: 88,
                  child: DropdownButtonFormField<int?>(
                    value: _yilFiltre, isDense: true, dropdownColor: const Color(0xFF0F2140),
                    style: const TextStyle(color: Colors.white, fontSize: 12.5), decoration: glassInputDeco('Yıl'),
                    items: [const DropdownMenuItem<int?>(value: null, child: Text('Tümü')), ...yillar.map((y) => DropdownMenuItem<int?>(value: y, child: Text('$y')))],
                    onChanged: (v) { setState(() => _yilFiltre = v); _yukle(); },
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _kayitlar.isEmpty
              ? Center(child: Text('Kayıt bulunamadı.', style: TextStyle(color: Colors.white.withOpacity(0.7))))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 100),
                  itemCount: _kayitlar.length,
                  itemBuilder: (_, i) {
                    final k = _kayitlar[i];
                    final baslik = k.tur == 'Gider' ? (k.kategori.isEmpty ? 'Yakıt Gideri' : k.kategori) : (k.sirketAd ?? 'Şirket');
                    final alt = [tarihTr(k.tarih), k.tur, if (k.plakaAd != null) k.plakaAd!, if (k.aciklama.isNotEmpty) k.aciklama].join(' • ');
                    return GlassCard(
                      margin: const EdgeInsets.symmetric(vertical: 5),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      borderRadius: 18,
                      tint: k.vurguRengi,
                      borderColor: k.vurguRengi,
                      child: Row(
                        children: [
                          Container(width: 5, height: 42, decoration: BoxDecoration(color: k.vurguRengi, borderRadius: BorderRadius.circular(4))),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(child: Text(baslik, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14.5))),
                                    Text(tutarFormatla(k.tutar), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(alt, style: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 12)),
                              ],
                            ),
                          ),
                          IconButton(tooltip: 'Düzenle', icon: const Icon(Icons.edit_outlined, color: kCyanGlow, size: 20), onPressed: () => _duzenle(k)),
                          IconButton(tooltip: 'Sil', icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20), onPressed: () => _sil(k)),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

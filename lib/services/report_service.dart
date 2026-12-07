import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../models/models.dart';
import 'db_service.dart';

/// %100 Web (iOS PWA) + Android + Windows uyumlu (dart:io File kullanmadan!) PDF ve Renkli Excel servisi.
class ReportService {
  ReportService._();
  static final ReportService instance = ReportService._();

  pw.ThemeData? _cachedTheme;

  Future<pw.ThemeData> _pdfTemasi() async {
    if (_cachedTheme != null) return _cachedTheme!;
    final regData = await rootBundle.load('assets/fonts/FontRegular.ttf');
    final boldData = await rootBundle.load('assets/fonts/FontBold.ttf');
    _cachedTheme = pw.ThemeData.withFont(base: pw.Font.ttf(regData), bold: pw.Font.ttf(boldData));
    return _cachedTheme!;
  }

  Future<void> aylikPdfPaylas(int yil, int ay) async {
    final kayitlar = await DbService.instance.islemleriGetir(yil: yil, ay: ay);
    final ayAdi = aylarTr[ay - 1];

    final fMap = <String, double>{};
    final oMap = <String, double>{};
    final gKatMap = <String, double>{};
    final giderler = <IslemKaydi>[];

    for (final k in kayitlar) {
      if (k.tur == 'Fatura') {
        fMap[k.sirketAd ?? 'Bilinmeyen'] = (fMap[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
      } else if (k.tur == 'Ödeme') {
        oMap[k.sirketAd ?? 'Bilinmeyen'] = (oMap[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
      } else if (k.tur == 'Gider') {
        final kat = k.kategori.isEmpty ? 'Yakıt Gideri' : k.kategori;
        gKatMap[kat] = (gKatMap[kat] ?? 0) + k.tutar;
        giderler.add(k);
      }
    }

    final sirketler = ({...fMap.keys, ...oMap.keys}).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final topF = fMap.values.fold(0.0, (a, b) => a + b);
    final topO = oMap.values.fold(0.0, (a, b) => a + b);
    final topG = gKatMap.values.fold(0.0, (a, b) => a + b);
    final netNakit = topO - topG;

    final theme = await _pdfTemasi();
    final pdf = pw.Document(theme: theme);
    final navy = PdfColor.fromInt(0xFF0F2140);
    final emerald = PdfColor.fromInt(0xFF059669);
    final lightBg = PdfColor.fromInt(0xFFF1F5F9);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: pw.BoxDecoration(color: navy, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('AYLIK FİNANSAL RAPOR — ${ayAdi.toUpperCase()} $yil',
                        style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 3),
                    pw.Text('Oluşturma Tarihi: ${tarihTr(tarihIso(DateTime.now()))}',
                        style: const pw.TextStyle(color: PdfColors.grey300, fontSize: 8.5)),
                  ],
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: pw.BoxDecoration(color: emerald, borderRadius: pw.BorderRadius.circular(4)),
                  child: pw.Text('AYLIK ÖZET',
                      style: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold)),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            children: [
              _pdfKpi('Kesilen Fatura', tutarFormatla(topF), navy),
              pw.SizedBox(width: 8),
              _pdfKpi('Alınan Ödeme', tutarFormatla(topO), PdfColor.fromInt(0xFF0284C7)),
              pw.SizedBox(width: 8),
              _pdfKpi('Toplam Gider', tutarFormatla(topG), PdfColor.fromInt(0xFFD97706)),
              pw.SizedBox(width: 8),
              _pdfKpi('Kalan Net Para', tutarFormatla(netNakit), emerald),
            ],
          ),
          pw.SizedBox(height: 16),
          if (sirketler.isNotEmpty) ...[
            pw.Text('ŞİRKET BAZLI FATURA & ÖDEME GRAFİĞİ',
                style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: navy)),
            pw.SizedBox(height: 6),
            _pdfYatayGrafik(sirketler, fMap, oMap, navy, emerald),
            pw.SizedBox(height: 16),
          ],
          pw.Text('ŞİRKET BAZLI AYLIK HESAP ÖZETİ',
              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: navy)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold),
            headerDecoration: pw.BoxDecoration(color: navy),
            cellStyle: const pw.TextStyle(fontSize: 8),
            oddRowDecoration: pw.BoxDecoration(color: lightBg),
            headers: ['Şirket Adı', 'Kesilen Fatura', 'Alınan Ödeme', 'Bakiye', 'Durum'],
            data: [
              ...sirketler.map((s) {
                final fv = fMap[s] ?? 0;
                final ov = oMap[s] ?? 0;
                final bk = fv - ov;
                final d = bk > 0.005 ? 'Alacak Var' : (bk < -0.005 ? 'Fazla Ödeme' : 'Kapandı');
                return [s, tutarFormatla(fv), tutarFormatla(ov), tutarFormatla(bk), d];
              }),
              ['GENEL TOPLAM', tutarFormatla(topF), tutarFormatla(topO), tutarFormatla(topF - topO), ''],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text('AYLIK GİDERLER (YAKIT, BAKIM, HGS, LASTİK, SİGORTA)',
              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: navy)),
          pw.SizedBox(height: 6),
          if (giderler.isEmpty)
            pw.Text('Bu ay kayıtlı gider bulunmamaktadır.', style: const pw.TextStyle(fontSize: 8.5))
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold),
              headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFB45309)),
              cellStyle: const pw.TextStyle(fontSize: 8),
              oddRowDecoration: pw.BoxDecoration(color: lightBg),
              headers: ['Tarih', 'Kategori', 'Plaka', 'Açıklama', 'Tutar'],
              data: [
                ...giderler.reversed.map((g) => [
                      tarihTr(g.tarih),
                      g.kategori.isEmpty ? 'Yakıt Gideri' : g.kategori,
                      g.plakaAd ?? '-',
                      g.aciklama,
                      tutarFormatla(g.tutar),
                    ]),
                ['', 'TOPLAM GİDER', '', '', tutarFormatla(topG)],
              ],
            ),
          pw.SizedBox(height: 14),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFECFDF5),
              border: pw.Border.all(color: emerald, width: 1.2),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('EN SON KALAN NET PARA (Alınan Ödeme - Giderler): ${tutarFormatla(netNakit)}',
                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: emerald)),
                pw.SizedBox(height: 3),
                pw.Text('Fatura Bazlı Net Kâr (Kesilen Fatura - Giderler): ${tutarFormatla(topF - topG)}',
                    style: const pw.TextStyle(fontSize: 8.5)),
              ],
            ),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    await Printing.sharePdf(bytes: bytes, filename: 'FATIRA_Aylik_${yil}_${ay.toString().padLeft(2, '0')}_$ayAdi.pdf');
  }

  Future<void> yillikPdfPaylas(int yil) async {
    final kayitlar = await DbService.instance.islemleriGetir(yil: yil);
    final ayF = List<double>.filled(12, 0);
    final ayO = List<double>.filled(12, 0);
    final ayG = List<double>.filled(12, 0);
    final firmaF = <String, double>{};
    final firmaO = <String, double>{};

    for (final k in kayitlar) {
      final m = (int.tryParse(k.tarih.substring(5, 7)) ?? 1) - 1;
      if (m < 0 || m > 11) continue;
      if (k.tur == 'Fatura') {
        ayF[m] += k.tutar;
        firmaF[k.sirketAd ?? 'Bilinmeyen'] = (firmaF[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
      } else if (k.tur == 'Ödeme') {
        ayO[m] += k.tutar;
        firmaO[k.sirketAd ?? 'Bilinmeyen'] = (firmaO[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
      } else if (k.tur == 'Gider') {
        ayG[m] += k.tutar;
      }
    }

    final topF = ayF.fold(0.0, (a, b) => a + b);
    final topO = ayO.fold(0.0, (a, b) => a + b);
    final topG = ayG.fold(0.0, (a, b) => a + b);
    final sirketler = ({...firmaF.keys, ...firmaO.keys}).toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    final theme = await _pdfTemasi();
    final pdf = pw.Document(theme: theme);
    final navy = PdfColor.fromInt(0xFF0F2140);
    final emerald = PdfColor.fromInt(0xFF059669);
    final lightBg = PdfColor.fromInt(0xFFF1F5F9);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(color: navy, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Text('YILLIK FİNANSAL ÖZET VE KÂR RAPORU — $yil',
                style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              _pdfKpi('$yil Fatura', tutarFormatla(topF), navy),
              pw.SizedBox(width: 8),
              _pdfKpi('$yil Ödeme', tutarFormatla(topO), PdfColor.fromInt(0xFF0284C7)),
              pw.SizedBox(width: 8),
              _pdfKpi('$yil Giderler', tutarFormatla(topG), PdfColor.fromInt(0xFFD97706)),
              pw.SizedBox(width: 8),
              _pdfKpi('$yil Net Kâr', tutarFormatla(topO - topG), emerald),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text('12 AYLIK PERFORMANS TABLOSU',
              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: navy)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
            headerDecoration: pw.BoxDecoration(color: navy),
            cellStyle: const pw.TextStyle(fontSize: 7.8),
            oddRowDecoration: pw.BoxDecoration(color: lightBg),
            headers: ['Ay', 'Fatura', 'Alınan Ödeme', 'Giderler', 'Nakit Kâr', 'Tahakkuk Kârı'],
            data: [
              for (int m = 0; m < 12; m++)
                [aylarTr[m], tutarFormatla(ayF[m]), tutarFormatla(ayO[m]), tutarFormatla(ayG[m]), tutarFormatla(ayO[m] - ayG[m]), tutarFormatla(ayF[m] - ayG[m])],
              ['$yil TOPLAMI', tutarFormatla(topF), tutarFormatla(topO), tutarFormatla(topG), tutarFormatla(topO - topG), tutarFormatla(topF - topG)],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Text('FİRMA BAZLI YIL SONU KAPANIŞ',
              style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: navy)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold),
            headerDecoration: pw.BoxDecoration(color: navy),
            cellStyle: const pw.TextStyle(fontSize: 8),
            oddRowDecoration: pw.BoxDecoration(color: lightBg),
            headers: ['Şirket Adı', 'Yıllık Fatura', 'Yıllık Ödeme', 'Yıl Sonu Bakiye', 'Durum'],
            data: sirketler.map((s) {
              final fv = firmaF[s] ?? 0;
              final ov = firmaO[s] ?? 0;
              final bk = fv - ov;
              final d = bk > 0.005 ? 'Alacak Var' : (bk < -0.005 ? 'Fazla Ödeme' : 'Kapandı');
              return [s, tutarFormatla(fv), tutarFormatla(ov), tutarFormatla(bk), d];
            }).toList(),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    await Printing.sharePdf(bytes: bytes, filename: 'FATIRA_Yillik_$yil.pdf');
  }

  Future<void> sirketEkstresiPdfPaylas(Sirket sirket) async {
    final kayitlar = await DbService.instance.islemleriGetir(sirketIdFiltre: sirket.id);
    final kronolojik = kayitlar.reversed.toList();
    double topF = 0, topO = 0;
    for (final k in kronolojik) {
      if (k.tur == 'Fatura') topF += k.tutar;
      if (k.tur == 'Ödeme') topO += k.tutar;
    }
    final bakiye = topF - topO;
    final durumMetni = bakiye > 0.005
        ? 'KALAN ALACAK: ${tutarFormatla(bakiye)}'
        : (bakiye < -0.005 ? 'FAZLA ALINAN ÖDEME: ${tutarFormatla(bakiye.abs())}' : 'HESAP KAPANDI (0,00 ₺)');

    final theme = await _pdfTemasi();
    final pdf = pw.Document(theme: theme);
    final navy = PdfColor.fromInt(0xFF0F2140);
    final emerald = PdfColor.fromInt(0xFF059669);
    final lightBg = PdfColor.fromInt(0xFFF1F5F9);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(color: navy, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('CARİ HESAP EKSTRESİ — ${sirket.ad.toUpperCase()}',
                    style: pw.TextStyle(color: PdfColors.white, fontSize: 14, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 3),
                pw.Text('Ekstre Tarihi: ${tarihTr(tarihIso(DateTime.now()))}',
                    style: const pw.TextStyle(color: PdfColors.grey300, fontSize: 8.5)),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              _pdfKpi('Toplam Fatura', tutarFormatla(topF), navy),
              pw.SizedBox(width: 8),
              _pdfKpi('Toplam Ödeme', tutarFormatla(topO), PdfColor.fromInt(0xFF0284C7)),
              pw.SizedBox(width: 8),
              _pdfKpi('Güncel Bakiye', tutarFormatla(bakiye), bakiye > 0.005 ? PdfColor.fromInt(0xFFDC2626) : emerald),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(color: PdfColors.white, fontSize: 8.5, fontWeight: pw.FontWeight.bold),
            headerDecoration: pw.BoxDecoration(color: navy),
            cellStyle: const pw.TextStyle(fontSize: 8),
            oddRowDecoration: pw.BoxDecoration(color: lightBg),
            headers: ['Tarih', 'İşlem Türü', 'Plaka', 'Açıklama', 'Fatura', 'Ödeme'],
            data: [
              ...kronolojik.map((k) => [
                    tarihTr(k.tarih), k.tur, k.plakaAd ?? '-', k.aciklama,
                    k.tur == 'Fatura' ? tutarFormatla(k.tutar) : '',
                    k.tur == 'Ödeme' ? tutarFormatla(k.tutar) : '',
                  ]),
              ['', 'GENEL TOPLAM', '', '', tutarFormatla(topF), tutarFormatla(topO)],
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: bakiye > 0.005 ? PdfColor.fromInt(0xFFFEF2F2) : PdfColor.fromInt(0xFFECFDF5),
              border: pw.Border.all(color: bakiye > 0.005 ? PdfColor.fromInt(0xFFDC2626) : emerald),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(durumMetni,
                style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold,
                    color: bakiye > 0.005 ? PdfColor.fromInt(0xFFDC2626) : emerald)),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    final safeName = sirket.ad.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    await Printing.sharePdf(bytes: bytes, filename: 'FATIRA_Ekstre_$safeName.pdf');
  }

  pw.Widget _pdfKpi(String baslik, String deger, PdfColor renk) => pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromInt(0xFFF8FAFC),
            border: pw.Border.all(color: renk, width: 1.1),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            children: [
              pw.Text(baslik, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: renk)),
              pw.SizedBox(height: 3),
              pw.Text(deger, style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
            ],
          ),
        ),
      );

  pw.Widget _pdfYatayGrafik(List<String> sirketler, Map<String, double> fMap, Map<String, double> oMap, PdfColor navy, PdfColor emerald) {
    double maxVal = 1;
    for (final s in sirketler) {
      if ((fMap[s] ?? 0) > maxVal) maxVal = fMap[s]!;
      if ((oMap[s] ?? 0) > maxVal) maxVal = oMap[s]!;
    }
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(6)),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(children: [
            pw.Container(width: 10, height: 6, color: navy), pw.SizedBox(width: 4), pw.Text('Fatura', style: const pw.TextStyle(fontSize: 7.5)),
            pw.SizedBox(width: 12),
            pw.Container(width: 10, height: 6, color: emerald), pw.SizedBox(width: 4), pw.Text('Ödeme', style: const pw.TextStyle(fontSize: 7.5)),
          ]),
          pw.SizedBox(height: 8),
          ...sirketler.take(8).map((s) {
            final f = fMap[s] ?? 0;
            final o = oMap[s] ?? 0;
            return pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 5),
              child: pw.Row(children: [
                pw.SizedBox(width: 90, child: pw.Text(s, style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold))),
                pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Row(children: [
                    pw.Container(width: (f / maxVal) * 250, height: 6, color: navy), pw.SizedBox(width: 4),
                    pw.Text(tutarFormatla(f), style: const pw.TextStyle(fontSize: 6.5)),
                  ]),
                  pw.SizedBox(height: 2),
                  pw.Row(children: [
                    pw.Container(width: (o / maxVal) * 250, height: 6, color: emerald), pw.SizedBox(width: 4),
                    pw.Text(tutarFormatla(o), style: const pw.TextStyle(fontSize: 6.5)),
                  ]),
                ]),
              ]),
            );
          }),
        ],
      ),
    );
  }

  xl.CellStyle _xlHeaderStyle() => xl.CellStyle(
        bold: true, fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
        backgroundColorHex: xl.ExcelColor.fromHexString('#0F2140'), horizontalAlign: xl.HorizontalAlign.Center,
      );
  xl.CellStyle _xlTotalStyle() => xl.CellStyle(
        bold: true, fontColorHex: xl.ExcelColor.fromHexString('#0F2140'), backgroundColorHex: xl.ExcelColor.fromHexString('#E2E8F0'),
      );
  xl.CellStyle _xlBadgeStyle(String bgHex, String fgHex) => xl.CellStyle(
        bold: true, backgroundColorHex: xl.ExcelColor.fromHexString(bgHex),
        fontColorHex: xl.ExcelColor.fromHexString(fgHex), horizontalAlign: xl.HorizontalAlign.Center,
      );

  Future<void> aylikExcelPaylas(int yil, int ay) async {
    final kayitlar = await DbService.instance.islemleriGetir(yil: yil, ay: ay);
    final ayAdi = aylarTr[ay - 1];
    final wb = xl.Excel.createExcel();
    final ws = wb['Genel Özet'];
    wb.delete('Sheet1');

    ws.cell(xl.CellIndex.indexByString('A1'))..value = xl.TextCellValue('FATIRA — AYLIK RAPOR (${ayAdi.toUpperCase()} $yil)')..cellStyle = _xlHeaderStyle();
    ws.merge(xl.CellIndex.indexByString('A1'), xl.CellIndex.indexByString('E1'));

    final headers = ['Şirket Adı', 'Kesilen Fatura (₺)', 'Alınan Ödeme (₺)', 'Bakiye (₺)', 'Hesap Durumu'];
    for (int c = 0; c < headers.length; c++) {
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))..value = xl.TextCellValue(headers[c])..cellStyle = _xlHeaderStyle();
    }

    final fMap = <String, double>{};
    final oMap = <String, double>{};
    double topG = 0;
    for (final k in kayitlar) {
      if (k.tur == 'Fatura') fMap[k.sirketAd ?? 'Bilinmeyen'] = (fMap[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
      if (k.tur == 'Ödeme') oMap[k.sirketAd ?? 'Bilinmeyen'] = (oMap[k.sirketAd ?? 'Bilinmeyen'] ?? 0) + k.tutar;
      if (k.tur == 'Gider') topG += k.tutar;
    }

    final sirketler = ({...fMap.keys, ...oMap.keys}).toList()..sort();
    double topF = 0, topO = 0;
    int r = 3;
    for (int i = 0; i < sirketler.length; i++) {
      final s = sirketler[i];
      final fv = fMap[s] ?? 0, ov = oMap[s] ?? 0, bk = fv - ov;
      topF += fv; topO += ov;
      final st = xl.CellStyle(backgroundColorHex: xl.ExcelColor.fromHexString(i % 2 == 1 ? '#F8FAFC' : '#FFFFFF'));
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r))..value = xl.TextCellValue(s)..cellStyle = st;
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r))..value = xl.DoubleCellValue(fv)..cellStyle = st;
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r))..value = xl.DoubleCellValue(ov)..cellStyle = st;
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r))..value = xl.DoubleCellValue(bk)..cellStyle = st;
      final dc = ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r));
      if (bk > 0.005) {
        dc..value = xl.TextCellValue('Alacak Var')..cellStyle = _xlBadgeStyle('#FEE2E2', '#991B1B');
      } else if (bk < -0.005) {
        dc..value = xl.TextCellValue('Fazla Ödeme')..cellStyle = _xlBadgeStyle('#D1FAE5', '#065F46');
      } else {
        dc..value = xl.TextCellValue('Kapandı')..cellStyle = _xlBadgeStyle('#E0F2FE', '#075985');
      }
      r++;
    }

    final tot = [xl.TextCellValue('GENEL TOPLAM'), xl.DoubleCellValue(topF), xl.DoubleCellValue(topO), xl.DoubleCellValue(topF - topO), xl.TextCellValue('')];
    for (int c = 0; c < tot.length; c++) {
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))..value = tot[c]..cellStyle = _xlTotalStyle();
    }
    r += 2;
    ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r))..value = xl.TextCellValue('Toplam Giderler')..cellStyle = _xlBadgeStyle('#FEF3C7', '#92400E');
    ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r))..value = xl.DoubleCellValue(topG)..cellStyle = _xlBadgeStyle('#FEF3C7', '#92400E');
    r++;
    ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r))..value = xl.TextCellValue('EN SON KALAN NET PARA')..cellStyle = _xlBadgeStyle('#D1FAE5', '#065F46');
    ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r))..value = xl.DoubleCellValue(topO - topG)..cellStyle = _xlBadgeStyle('#D1FAE5', '#065F46');

    for (int c = 0; c < 5; c++) {
      ws.setColumnWidth(c, c == 0 ? 30 : 20);
    }

    final bytes = Uint8List.fromList(wb.encode()!);
    final fname = 'FATIRA_Aylik_${yil}_${ay.toString().padLeft(2, '0')}_$ayAdi.xlsx';
    await Share.shareXFiles([XFile.fromData(bytes, name: fname, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')], subject: fname);
  }

  Future<void> yillikExcelPaylas(int yil) async {
    final kayitlar = await DbService.instance.islemleriGetir(yil: yil);
    final wb = xl.Excel.createExcel();
    final ws = wb['Yıllık Özet ve Kâr'];
    wb.delete('Sheet1');

    ws.cell(xl.CellIndex.indexByString('A1'))..value = xl.TextCellValue('FATIRA — YILLIK ÖZET VE KÂR ($yil)')..cellStyle = _xlHeaderStyle();
    ws.merge(xl.CellIndex.indexByString('A1'), xl.CellIndex.indexByString('F1'));
    final headers = ['Ay', 'Kesilen Fatura (₺)', 'Alınan Ödeme (₺)', 'Toplam Gider (₺)', 'Nakit Kâr (₺)', 'Tahakkuk Kârı (₺)'];
    for (int c = 0; c < headers.length; c++) {
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 2))..value = xl.TextCellValue(headers[c])..cellStyle = _xlHeaderStyle();
      ws.setColumnWidth(c, 20);
    }

    final ayF = List<double>.filled(12, 0), ayO = List<double>.filled(12, 0), ayG = List<double>.filled(12, 0);
    for (final k in kayitlar) {
      final m = (int.tryParse(k.tarih.substring(5, 7)) ?? 1) - 1;
      if (m < 0 || m > 11) continue;
      if (k.tur == 'Fatura') ayF[m] += k.tutar;
      if (k.tur == 'Ödeme') ayO[m] += k.tutar;
      if (k.tur == 'Gider') ayG[m] += k.tutar;
    }

    for (int m = 0; m < 12; m++) {
      final st = xl.CellStyle(backgroundColorHex: xl.ExcelColor.fromHexString(m % 2 == 1 ? '#F8FAFC' : '#FFFFFF'));
      final vals = [xl.TextCellValue(aylarTr[m]), xl.DoubleCellValue(ayF[m]), xl.DoubleCellValue(ayO[m]), xl.DoubleCellValue(ayG[m]), xl.DoubleCellValue(ayO[m] - ayG[m]), xl.DoubleCellValue(ayF[m] - ayG[m])];
      for (int c = 0; c < vals.length; c++) {
        ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 3 + m))..value = vals[c]..cellStyle = st;
      }
    }

    final tF = ayF.fold(0.0, (a, b) => a + b), tO = ayO.fold(0.0, (a, b) => a + b), tG = ayG.fold(0.0, (a, b) => a + b);
    final tot = [xl.TextCellValue('$yil TOPLAMI'), xl.DoubleCellValue(tF), xl.DoubleCellValue(tO), xl.DoubleCellValue(tG), xl.DoubleCellValue(tO - tG), xl.DoubleCellValue(tF - tG)];
    for (int c = 0; c < tot.length; c++) {
      ws.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 15))..value = tot[c]..cellStyle = _xlTotalStyle();
    }

    final bytes = Uint8List.fromList(wb.encode()!);
    final fname = 'FATIRA_Yillik_$yil.xlsx';
    await Share.shareXFiles([XFile.fromData(bytes, name: fname, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')], subject: fname);
  }
}

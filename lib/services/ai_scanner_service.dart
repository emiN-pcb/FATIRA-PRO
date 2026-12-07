import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

class TarananBelge {
  final String? tarih; // YYYY-MM-DD
  final double? tutar;
  final String? sirket;
  final String? plaka;
  final String? kategori;
  final String aciklama;

  TarananBelge({
    this.tarih,
    this.tutar,
    this.sirket,
    this.plaka,
    this.kategori,
    this.aciklama = '',
  });
}

/// Fatura fotoğrafı, ödeme dekontu ve yakıt fişinden otomatik bilgi çıkaran ücretsiz Gemini Flash servisi.
class AiScannerService {
  AiScannerService._();
  static final AiScannerService instance = AiScannerService._();

  static const _keyApi = 'fatira_gemini_api_key';

  Future<String> apiKeyGetir() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyApi) ?? '';
    return saved.isNotEmpty ? saved : AppConfig.defaultGeminiApiKey;
  }

  Future<void> apiKeyKaydet(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyApi, key.trim());
  }

  /// [belgeTuru]: 'Fatura', 'Ödeme' veya 'Gider'
  Future<TarananBelge> belgeyiTara({
    required Uint8List imageBytes,
    required String mimeType,
    required String belgeTuru,
  }) async {
    final apiKey = await apiKeyGetir();
    if (apiKey.isEmpty) {
      throw Exception(
        'Otomatik belge okuma için Ayarlar ekranından ücretsiz Gemini API Anahtarı (aistudio.google.com) girin.',
      );
    }

    final prompt = '''
Bu görüntü bir Türkçe "$belgeTuru" belgesidir (fatura, banka ödeme dekontu veya yakıt/bakım fişi).
Görüntüden bilgileri çıkar ve SADECE geçerli saf JSON döndür (başka hiçbir metin veya markdown yazma):
{
  "tarih": "YYYY-MM-DD formatında belge tarihi, bulunamazsa null",
  "tutar": genel toplam veya ödenen net tutar (sadece ondalıklı sayı, örn 18500.50, bulunamazsa null),
  "sirket": "faturanın kesildiği veya ödemeyi gönderen şirket/kişi adı, bulunamazsa null",
  "plaka": "varsa araç plakası (örn 42 ABC 123), yoksa null",
  "kategori": "Gider belgesiyse şunlardan en uygunu: Yakıt Gideri, Bakım / Tamir, HGS / OGS, Lastik, Sigorta / Kasko; değilse null",
  "aciklama": "kısa özet (örn istasyon adı, fatura no, dekont açıklaması)"
}
''';

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
    );
    final body = jsonEncode({
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inline_data': {
                'mime_type': mimeType,
                'data': base64Encode(imageBytes),
              }
            }
          ]
        }
      ],
      'generationConfig': {'responseMimeType': 'application/json'}
    });

    final resp = await http
        .post(uri, headers: {'Content-Type': 'application/json'}, body: body)
        .timeout(const Duration(seconds: 30));

    if (resp.statusCode >= 300) {
      throw Exception('Belge okuma servisi hatası (${resp.statusCode}). API anahtarınızı kontrol edin.');
    }

    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final candidates = data['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) {
      throw Exception('Belgeden bilgi okunamadı, daha net bir fotoğraf deneyin.');
    }
    var rawText = candidates[0]['content']['parts'][0]['text'].toString().trim();
    rawText = rawText.replaceAll('```json', '').replaceAll('```', '').trim();
    final parsed = jsonDecode(rawText) as Map<String, dynamic>;

    return TarananBelge(
      tarih: parsed['tarih']?.toString(),
      tutar: (parsed['tutar'] as num?)?.toDouble(),
      sirket: parsed['sirket']?.toString(),
      plaka: parsed['plaka']?.toString(),
      kategori: parsed['kategori']?.toString(),
      aciklama: parsed['aciklama']?.toString() ?? '',
    );
  }
}

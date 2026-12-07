import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

class GuncellemeBilgisi {
  final String yeniSurum;
  final String indirmeUrl;
  final String notlar;

  GuncellemeBilgisi({required this.yeniSurum, required this.indirmeUrl, required this.notlar});
}

/// GitHub Releases üzerinden otomatik yeni sürüm kontrolü yapar.
class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  Future<GuncellemeBilgisi?> kontrolEt() async {
    try {
      final uri = Uri.parse('https://api.github.com/repos/${AppConfig.githubRepo}/releases/latest');
      final resp = await http.get(uri, headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;

      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final tag = (data['tag_name']?.toString() ?? '').replaceFirst(RegExp(r'^[vV]'), '');
      final htmlUrl = data['html_url']?.toString() ?? '';
      final body = data['body']?.toString() ?? 'Yeni sürüm indirilebilir.';

      if (tag.isNotEmpty && _dahaYeniMi(tag, AppConfig.appVersion)) {
        return GuncellemeBilgisi(yeniSurum: tag, indirmeUrl: htmlUrl, notlar: body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  bool _dahaYeniMi(String remote, String local) {
    final r = remote.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final l = local.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (int i = 0; i < 3; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }

  Future<void> guncellemeSayfasiniAc(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

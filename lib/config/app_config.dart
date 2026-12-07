class AppConfig {
  AppConfig._();

  static const String appVersion = '6.0.0';
  static const String githubRepo = 'emiN-pcb/tasima-finans-takip';
  static const String webAppUrl = 'https://emin-pcb.github.io/tasima-finans-takip/';

  // Gömülü Supabase Bulut Senkronizasyon Bilgileri
  static const String supabaseUrl = 'https://bbclnagtpvrllcuchuta.supabase.co';
  static const String supabasePublishableKey =
      'sb_publishable_zTBH-qUN2ghVPZc5ce6cLQ_-4HxCI6U';

  // İsteğe bağlı: Ücretsiz Google Gemini API anahtarını buraya yazabilir
  // veya kullanıcıların Ayarlar ekranından girmesini sağlayabilirsiniz.
  static const String defaultGeminiApiKey = '';
}

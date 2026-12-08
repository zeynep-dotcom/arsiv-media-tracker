/// API anahtarları. Derleme sırasında env.json dosyasından gelir:
///   flutter run --dart-define-from-file=env.json
/// env.json Git'e eklenmez; örnek için env.example.json dosyasına bak.
class Env {
  Env._();

  static const tmdbToken = String.fromEnvironment('TMDB_TOKEN');
  static const googleBooksKey = String.fromEnvironment('GOOGLE_BOOKS_KEY');
  static const rawgKey = String.fromEnvironment('RAWG_KEY');

  /// Logolu şifre sıfırlama e-postasını gönderen sunucu (email_worker/).
  /// Gizli değildir; env.json'da RESET_MAIL_URL ile değiştirilebilir.
  /// Boşsa Firebase'in kendi e-postası kullanılır.
  static const resetMailUrl = String.fromEnvironment(
    'RESET_MAIL_URL',
    defaultValue: 'https://arsiv-eposta.arsiv-eposta.workers.dev/sifre-sifirla',
  );

  static Uri? get resetMailUri =>
      resetMailUrl.isEmpty ? null : Uri.parse(resetMailUrl);
}

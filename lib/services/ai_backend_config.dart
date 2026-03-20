class AiBackendConfig {
  const AiBackendConfig._();

  // TODO: Pon aqui la URL publica de tu backend si no usaras --dart-define.
  // Ejemplo APK:
  // static const String _fallbackBaseUrl = 'https://tu-backend.onrender.com';
  static const String _fallbackBaseUrl = '';

  // TODO: Si prefieres no tocar el codigo, pasa la URL al compilar:
  // flutter build apk --dart-define=AI_BACKEND_URL=https://tu-backend.onrender.com
  static const String _envBaseUrl =
      String.fromEnvironment('AI_BACKEND_URL', defaultValue: '');

  static String get baseUrl {
    final envUrl = _envBaseUrl.trim();
    if (envUrl.isNotEmpty) return envUrl;
    return _fallbackBaseUrl.trim();
  }

  // TODO: Si prefieres una ruta distinta, cambia este endpoint.
  static const String bookInsightPath = '/ai/book-insight';

  static bool get isConfigured => baseUrl.trim().isNotEmpty;
}

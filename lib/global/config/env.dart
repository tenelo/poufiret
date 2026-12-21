class Env {
  static const String apiBaseUrl = String.fromEnvironment(
    'POUFIRET_API_URL',
    defaultValue: 'https://app.tchilminservices.com',
  );

  static const String apiPrefix = '/api/v1';
}

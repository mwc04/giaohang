class FirebaseConfig {
  // Firebase configuration
  static const Map<String, String> firebaseOptions = {
    'apiKey': 'AIzaSyA30P_lY3D-ggdCuH2E-MYlR0jZfWpt-dM',
    'appId': '1:438339539178:android:29bd69f2b83a6198394793',
    'messagingSenderId': '438339539178',
    'projectId': 'shopfood-15523',
    'databaseURL':
        'https://shopfood-15523-default-rtdb.asia-southeast1.firebasedatabase.app',
    'storageBucket': 'shopfood-15523.firebasestorage.app',
  };

  // Helper getters
  static String get databaseUrl => firebaseOptions['databaseURL']!;

  static String get apiKey => firebaseOptions['apiKey']!;

  static String get projectId => firebaseOptions['projectId']!;

  static String get appId => firebaseOptions['appId']!;

  static String get messagingSenderId => firebaseOptions['messagingSenderId']!;

  static String get storageBucket => firebaseOptions['storageBucket']!;

  // Validate configuration
  static bool get isConfigured {
    // Check if all required fields are filled
    bool allFilled = firebaseOptions.values.every((value) => value.isNotEmpty);

    // Check if database URL is valid
    bool validUrl =
        databaseUrl.startsWith('https://') &&
        databaseUrl.contains('firebasedatabase.app');

    return allFilled && validUrl;
  }

  // Log configuration (for debugging)
  static void logConfig() {
    print('🔧 Firebase Configuration:');
    firebaseOptions.forEach((key, value) {
      print('   $key: $value');
    });
    print('   Valid: ${isConfigured ? "✅" : "❌"}');
  }
}

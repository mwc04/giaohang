import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';
import 'config/firebase_config.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/app_main_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/location_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔥 CHỈ KHỞI TẠO FIREBASE MỘT LẦN
  await _initializeFirebase();

  runApp(const MyApp());
}

Future<void> _initializeFirebase() async {
  try {
    if (!FirebaseConfig.isConfigured) {
      print('❌ Firebase configuration is incomplete');
      return;
    }

    // Kiểm tra xem Firebase đã được khởi tạo chưa
    if (Firebase.apps.isEmpty) {
      print('🚀 Initializing Firebase...');
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: FirebaseConfig.firebaseOptions['apiKey']!,
          appId: FirebaseConfig.firebaseOptions['appId']!,
          messagingSenderId:
              FirebaseConfig.firebaseOptions['messagingSenderId']!,
          projectId: FirebaseConfig.firebaseOptions['projectId']!,
          databaseURL: FirebaseConfig.databaseUrl,
          storageBucket: FirebaseConfig.firebaseOptions['storageBucket']!,
        ),
      );
      print('✅ Firebase initialized successfully');
    } else {
      print('✅ Firebase already initialized');
    }

    print('📱 Database URL: ${FirebaseConfig.databaseUrl}');
    print('📱 Project: ${FirebaseConfig.firebaseOptions['projectId']}');

    // 🔥 TEST FIREBASE NGAY SAU KHI KHỞI TẠO
    await _testFirebaseConnection();
  } catch (e, stackTrace) {
    print('❌ Firebase initialization failed: $e');
    print('📌 Stack trace: $stackTrace');

    print('🔍 Current Firebase Config:');
    FirebaseConfig.firebaseOptions.forEach((key, value) {
      print('   $key: $value');
    });
  }
}

// 🔥 HÀM TEST FIREBASE CƠ BẢN
Future<void> _testFirebaseConnection() async {
  print('\n' + '=' * 60);
  print('🔥 FIREBASE CONNECTION TEST');
  print('=' * 60);

  try {
    final database = FirebaseDatabase.instance;
    final ref = database.ref();

    print('📡 Database URL: ${database.databaseURL}');

    // Test 1: Write operation
    print('\n✍️ Testing Write Operation...');
    await ref.child('test_connection').set({
      'app': 'ChomChom Food Delivery',
      'timestamp': DateTime.now().toIso8601String(),
      'test': 'Checking if Firebase works',
    });
    print('✅ Write successful');

    // Test 2: Read operation
    print('\n📖 Testing Read Operation...');
    final snapshot = await ref.child('test_connection').get();
    if (snapshot.exists) {
      print('✅ Read successful');
      final data = snapshot.value as Map;
      print('📊 Data:');
      data.forEach((key, value) {
        print('   • $key: $value');
      });
    } else {
      print('❌ No data found');
    }

    // Test 3: Check Rules
    print('\n🔐 Testing Rules...');
    try {
      // Thử đọc root để xem Rules có cho phép không
      final rootSnapshot = await ref.get();
      if (rootSnapshot.exists) {
        print('✅ Rules allow reading');
      } else {
        print('ℹ️ Rules may be restrictive or database empty');
      }
    } catch (e) {
      print('❌ Rules may be blocking access: $e');
    }

    // Clean up
    await ref.child('test_connection').remove();

    print('\n' + '=' * 60);
    print('🎉 FIREBASE IS WORKING!');
    print('=' * 60);
  } catch (e, stackTrace) {
    print('\n' + '=' * 60);
    print('❌ FIREBASE CONNECTION FAILED');
    print('=' * 60);
    print('ERROR: $e');

    // Phân tích lỗi
    if (e.toString().contains('permission_denied')) {
      print('\n⚠️ DIAGNOSIS: PERMISSION DENIED');
      print('   Firebase Rules are blocking access.');
      print('   Go to Firebase Console → Realtime Database → Rules');
      print('   Set to: { "rules": { ".read": true, ".write": true } }');
    } else if (e.toString().contains('database not found')) {
      print('\n⚠️ DIAGNOSIS: DATABASE NOT CREATED');
      print('   Realtime Database may not be created.');
      print('   Go to Firebase Console → Create Realtime Database');
    } else if (e.toString().contains('network error')) {
      print('\n⚠️ DIAGNOSIS: NETWORK ISSUE');
      print('   Check internet connection.');
      print('   Try on mobile data if on WiFi.');
    }
  }
}

// 🔥 HÀM DEBUG CHI TIẾT (chạy khi cần)
Future<void> runFirebaseDebugTest() async {
  print('\n' + '=' * 60);
  print('🔧 DETAILED FIREBASE DEBUG');
  print('=' * 60);

  try {
    // Kiểm tra Firebase đã khởi tạo chưa
    if (Firebase.apps.isEmpty) {
      print('❌ Firebase not initialized');
      return;
    }

    print('✅ Firebase is initialized');
    print('📱 App name: ${Firebase.app().name}');
    print('📱 App options: ${Firebase.app().options}');

    final database = FirebaseDatabase.instance;
    print('📡 Database instance: $database');
    print('🌐 Database URL: ${database.databaseURL}');

    // Test với URL trực tiếp
    print('\n🔗 Testing direct API call...');
    final testUrl = '${FirebaseConfig.databaseUrl}/debug_test.json';
    print('API URL: $testUrl');

    final ref = database.ref('debug_test');

    // Write test
    await ref.set({
      'debug': true,
      'time': DateTime.now().millisecondsSinceEpoch,
      'message': 'Debug test from app',
    });

    print('✅ Direct write successful');

    // Read back
    final data = await ref.get();
    print('✅ Direct read successful: ${data.value}');

    // Clean up
    await ref.remove();

    print('\n🎯 FIREBASE IS FULLY OPERATIONAL');
  } catch (e) {
    print('❌ Debug test failed: $e');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => CartProvider()),
        ChangeNotifierProvider(create: (_) => LocationProvider()),
      ],
      child: MaterialApp(
        title: 'ChomChom Food Delivery',
        debugShowCheckedModeBanner: false,

        // Theme
        theme: ThemeData(
          primaryColor: const Color(0xFFE53935),
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFFE53935),
            primary: const Color(0xFFE53935),
            secondary: const Color(0xFF43A047),
          ),
          scaffoldBackgroundColor: Colors.white,
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFE53935),
            foregroundColor: Colors.white,
            elevation: 0,
            centerTitle: true,
            iconTheme: IconThemeData(color: Colors.white),
          ),
          fontFamily: 'Inter',
          elevatedButtonTheme: ElevatedButtonThemeData(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey[400]!),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey[400]!),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Color(0xFFE53935), width: 2),
            ),
            filled: true,
            fillColor: Colors.grey[50],
          ),
          cardTheme: CardThemeData(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),

        // Home screen
        home: const AuthWrapper(),

        // Routes
        routes: {
          LoginScreen.routeName: (context) => const LoginScreen(),
          RegisterScreen.routeName: (context) => const RegisterScreen(),
        },
      ),
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  @override
  void initState() {
    super.initState();
    // Test Firebase connection sau khi init
    _testFirebaseAfterInit();
  }

  Future<void> _testFirebaseAfterInit() async {
    // Chờ một chút cho app khởi động
    await Future.delayed(const Duration(seconds: 2));

    print('\n📱 Testing Firebase in AuthWrapper...');

    try {
      final ref = FirebaseDatabase.instance.ref('app_test');
      await ref.set({
        'screen': 'AuthWrapper',
        'timestamp': DateTime.now().toIso8601String(),
      });

      print('✅ AuthWrapper Firebase test passed');

      // Clean up
      await ref.remove();
    } catch (e) {
      print('⚠️ AuthWrapper Firebase test failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();

    // Show loading while checking auth
    if (authProvider.isLoading) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Color(0xFFE53935)),
              SizedBox(height: 20),
              Text(
                'Đang khởi tạo ứng dụng...',
                style: TextStyle(fontSize: 16, color: Color(0xFF666666)),
              ),
              SizedBox(height: 8),
              Text(
                'ChomChom Food Delivery',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFE53935),
                ),
              ),
              SizedBox(height: 20),
              // 🔥 THÊM NÚT TEST FIREBASE
              ElevatedButton(
                onPressed: () {
                  runFirebaseDebugTest();
                },
                child: Text('Test Firebase Connection'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Navigate based on auth status
    return authProvider.isAuthenticated
        ? const AppMainScreen()
        : const LoginScreen();
  }
}

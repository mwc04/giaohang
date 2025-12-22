import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/app_main_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/location_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 🔥 INIT FIREBASE (CHUẨN FLUTTERFIRE)
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // 🔥 SET REALTIME DATABASE URL (ĐÚNG REGION)
  FirebaseDatabase.instance.databaseURL =
      'https://shopfood-15523-default-rtdb.asia-southeast1.firebasedatabase.app';

  // 🔥 TEST KẾT NỐI NGAY KHI START
  await testFirebaseConnection();

  runApp(const MyApp());
}

// =======================
// 🔥 TEST FIREBASE CƠ BẢN
// =======================
Future<void> testFirebaseConnection() async {
  print('\n============================================================');
  print('🔥 FIREBASE CONNECTION TEST');
  print('============================================================');

  try {
    final ref = FirebaseDatabase.instance.ref();

    print('📡 Database URL: ${FirebaseDatabase.instance.databaseURL}');

    // ✍️ WRITE TEST
    await ref.child('test_connection').set({
      'app': 'ChomChom Food Delivery',
      'time': DateTime.now().toIso8601String(),
      'status': 'Firebase connected',
    });
    print('✅ Write successful');

    // 📖 READ TEST
    final snapshot = await ref.child('test_connection').get();
    if (snapshot.exists) {
      print('✅ Read successful');
      print('📦 Data: ${snapshot.value}');
    }

    // 🧹 CLEAN
    await ref.child('test_connection').remove();

    print('🎉 FIREBASE IS WORKING');
  } catch (e) {
    print('❌ FIREBASE ERROR: $e');
  }

  print('============================================================\n');
}

// =======================
// 🔥 APP ROOT
// =======================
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
        theme: ThemeData(
          primaryColor: const Color(0xFFE53935),
          scaffoldBackgroundColor: Colors.white,
          appBarTheme: const AppBarTheme(
            backgroundColor: Color(0xFFE53935),
            foregroundColor: Colors.white,
            centerTitle: true,
          ),
        ),
        home: const AuthWrapper(),
        routes: {
          LoginScreen.routeName: (_) => const LoginScreen(),
          RegisterScreen.routeName: (_) => const RegisterScreen(),
        },
      ),
    );
  }
}

// =======================
// 🔐 AUTH WRAPPER
// =======================
class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return auth.isAuthenticated ? const AppMainScreen() : const LoginScreen();
  }
}

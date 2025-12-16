import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

class FirebaseDebug {
  static Future<void> runAllTests() async {
    print('\n' + '=' * 60);
    print('🔥 FIREBASE DEBUG TESTS');
    print('=' * 60);

    try {
      // Test 1: Initialize
      print('\n1️⃣ Initializing Firebase...');
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: 'AIzaSyA30P_lY3D-ggdCuH2E-MYlR0jZfWpt-dM',
          appId: '1:438339539178:android:29bd69f2b83a6198394793',
          messagingSenderId: '438339539178',
          projectId: 'shopfood-15523',
          databaseURL:
              'https://shopfood-15523-default-rtdb.asia-southeast1.firebasedatabase.app',
          storageBucket: 'shopfood-15523.firebasestorage.app',
        ),
      );
      print('✅ Firebase initialized');

      // Test 2: Database reference
      print('\n2️⃣ Creating database reference...');
      final DatabaseReference ref = FirebaseDatabase.instance.ref();
      print('✅ Ref created: ${ref.path}');
      print('📱 Full URL: ${FirebaseDatabase.instance.databaseURL}');

      // Test 3: Simple write
      print('\n3️⃣ Testing simple write...');
      await ref.child('debug_test').set({
        'app': 'ChomChom Food Debug',
        'timestamp': DateTime.now().toIso8601String(),
        'test': 'This should appear in Firebase Console',
      });
      print('✅ Write completed');

      // Test 4: Read back
      print('\n4️⃣ Testing read...');
      final snapshot = await ref.child('debug_test').get();
      if (snapshot.exists) {
        print('✅ Read successful!');
        print('📊 Data: ${snapshot.value}');
      } else {
        print('❌ No data found (write may have failed)');
      }

      // Test 5: Realtime listener
      print('\n5️⃣ Testing realtime listener...');
      bool listenerFired = false;
      final subscription = ref.child('realtime_debug').onValue.listen((event) {
        listenerFired = true;
        print('🎯 Realtime event: ${event.snapshot.value}');
      });

      // Trigger event
      await ref.child('realtime_debug').set({
        'event': 'test_realtime',
        'time': DateTime.now().millisecondsSinceEpoch,
      });

      // Wait a bit for listener
      await Future.delayed(Duration(seconds: 2));
      subscription.cancel();

      if (listenerFired) {
        print('✅ Realtime listener working');
      } else {
        print('⚠️ Realtime listener may not be working');
      }

      // Test 6: Write with ServerValue
      print('\n6️⃣ Testing ServerValue.timestamp...');
      await ref.child('server_value_test').set({
        'manual_time': DateTime.now().toIso8601String(),
        'server_time': ServerValue.timestamp,
      });
      print('✅ ServerValue test completed');

      // Test 7: Check what's in database
      print('\n7️⃣ Listing all data in root...');
      final rootSnapshot = await ref.get();
      if (rootSnapshot.exists) {
        final data = rootSnapshot.value as Map;
        print('📦 Total keys in root: ${data.length}');
        data.forEach((key, value) {
          print('   • $key: $value');
        });
      } else {
        print('📦 Database root is empty');
      }

      print('\n' + '=' * 60);
      print('🎉 ALL DEBUG TESTS COMPLETED');
      print('=' * 60);

      print('\n🔍 CHECK FIREBASE CONSOLE NOW:');
      print('   1. Go to: https://console.firebase.google.com/');
      print('   2. Select project: shopfood-15523');
      print('   3. Go to: Build → Realtime Database → Data');
      print(
        '   4. You should see: debug_test, realtime_debug, server_value_test',
      );
    } catch (e, stackTrace) {
      print('\n' + '=' * 60);
      print('❌ DEBUG TEST FAILED');
      print('=' * 60);
      print('Error: $e');
      print('Stack: $stackTrace');

      // Common errors
      if (e.toString().contains('permission_denied')) {
        print('\n⚠️ PERMISSION DENIED');
        print('   Double-check Rules in Firebase Console');
        print('   Current Rules should be:');
        print('   { "rules": { ".read": true, ".write": true } }');
      }

      if (e.toString().contains('database not found')) {
        print('\n⚠️ DATABASE NOT FOUND');
        print('   Make sure database is created in correct region');
        print(
          '   Current URL: https://shopfood-15523-default-rtdb.asia-southeast1.firebasedatabase.app',
        );
        print('   Region: asia-southeast1 (Singapore)');
      }
    }
  }
}

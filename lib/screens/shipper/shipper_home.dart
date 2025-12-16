import 'package:flutter/material.dart';

class ShipperHomeScreen extends StatelessWidget {
  const ShipperHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delivery_dining, size: 100, color: Colors.orange),
            const SizedBox(height: 20),
            const Text(
              'Shipper',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const Text('Chào mừng đến trang shipper'),
          ],
        ),
      ),
    );
  }
}

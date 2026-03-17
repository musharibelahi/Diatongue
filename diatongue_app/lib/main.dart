import 'package:flutter/material.dart';
import 'auth/login_screen.dart';
import 'services/model_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadModel();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'DiaTongue',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E6BFF)),
        scaffoldBackgroundColor: const Color(0xFFF1F3F6),
      ),
      home: const LoginScreen(),
    );
  }
}
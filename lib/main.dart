import 'package:flutter/material.dart';
import 'core/routes/app_routes.dart';
import 'features/splash/splash_screen.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'My App',
      theme: ThemeData(useMaterial3: true),
      routes: AppRoutes.routes,
      home: const SplashScreen(),
    );
  }
}

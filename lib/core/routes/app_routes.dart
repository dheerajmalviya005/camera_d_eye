import 'package:flutter/material.dart';
import '../../features/home/home_screen.dart';
import '../../features/splash/splash_screen.dart';

class AppRoutes {
  static Map<String, WidgetBuilder> routes = {
    '/splash': (context) => const SplashScreen(),
    '/home': (context) => const HomeScreen(),
  };
}

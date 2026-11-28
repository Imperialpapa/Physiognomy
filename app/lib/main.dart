import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'features/home/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 측정 조건을 일정하게 하려고 세로 화면으로 고정한다.
  SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  runApp(const GisaekApp());
}

class GisaekApp extends StatelessWidget {
  const GisaekApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF8D6E63);
    return MaterialApp(
      title: '기색',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: seed),
      darkTheme: ThemeData(colorSchemeSeed: seed, brightness: Brightness.dark),
      home: const HomeScreen(),
    );
  }
}

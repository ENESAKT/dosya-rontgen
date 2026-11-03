import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

void main() => runApp(const DosyaRontgenApp());

class DosyaRontgenApp extends StatelessWidget {
  const DosyaRontgenApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DosyaRöntgen',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr'),
      supportedLocales: const [Locale('tr')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(useMaterial3: true),
      home: const Scaffold(
        body: Center(child: Text('DosyaRöntgen')),
      ),
    );
  }
}

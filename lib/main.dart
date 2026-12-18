import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/screens/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Las claves viven en .env (ignorado por git); nunca en el código.
  await dotenv.load(fileName: '.env');
  await Supabase.initialize(
    url: dotenv.get(EnvKeys.supabaseUrl),
    publishableKey: dotenv.get(EnvKeys.supabaseKey),
  );

  runApp(const VendeYaApp());
}

class VendeYaApp extends StatelessWidget {
  const VendeYaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppTextos.nombreApp,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.claro,
      locale: const Locale('es', 'PE'),
      supportedLocales: const [Locale('es', 'PE'), Locale('es')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AuthGate(),
    );
  }
}

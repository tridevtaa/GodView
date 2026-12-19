import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_gate.dart';
import 'env.dart';
import 'push.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en_IN');
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  await Push.init();
  runApp(const GodviewApp());
}

class GodviewApp extends StatelessWidget {
  const GodviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Godview',
      debugShowCheckedModeBanner: false,
      theme: godviewTheme(),
      home: const AuthGate(),
    );
  }
}

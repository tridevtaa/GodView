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
  await loadAccent();
  runApp(const GodviewApp());
}

class GodviewApp extends StatefulWidget {
  const GodviewApp({super.key});

  @override
  State<GodviewApp> createState() => _GodviewAppState();
}

class _GodviewAppState extends State<GodviewApp> {
  @override
  void initState() {
    super.initState();
    accent.addListener(_repaint);
  }

  @override
  void dispose() {
    accent.removeListener(_repaint);
    super.dispose();
  }

  // A new school colour: rebuild every screen (open ones too) so each reads
  // it again, keeping where everyone is.
  void _repaint() {
    setState(() {});
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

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

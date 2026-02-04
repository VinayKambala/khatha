import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_config.dart';
import 'screens/app_start.dart';
import 'screens/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
      url: SupabaseConfig.supabaseUrl,
      anonKey: SupabaseConfig.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        )
    );

  runApp(const KaathaApp());
}

class KaathaApp extends StatelessWidget {
  const KaathaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Kaatha",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}



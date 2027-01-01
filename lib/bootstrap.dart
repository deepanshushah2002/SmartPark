import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/env.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'data/providers.dart';
import 'features/admin/admin_gate.dart';
import 'features/auth/auth_screens.dart';
import 'features/user/user_shell.dart';

enum AppMode { user, admin }

Future<void> runSmartPark(AppMode mode) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Env.isConfigured) {
    await Supabase.initialize(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);
  }
  runApp(ProviderScope(child: SmartParkApp(mode: mode)));
}

class SmartParkApp extends StatelessWidget {
  final AppMode mode;
  const SmartParkApp({super.key, required this.mode});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: mode == AppMode.admin ? 'SmartPark Admin' : 'SmartPark',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: !Env.isConfigured
          ? const SetupScreen()
          : (mode == AppMode.admin ? const AdminGate() : const UserGate()),
    );
  }
}

/// Shows the login flow or the app depending on the auth session.
class UserGate extends ConsumerWidget {
  const UserGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return session.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(body: ErrorView(e)),
      data: (s) => s == null ? const LoginScreen() : const UserShell(),
    );
  }
}

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.all(24), shrinkWrap: true, children: [
              const Brand(),
              const SizedBox(height: 24),
              Text('Connect your Supabase project', style: T.h1()),
              const SizedBox(height: 8),
              Text('SmartPark needs a backend before it can run. This takes about five minutes.', style: T.body(C.onSurfaceVariant)),
              const SizedBox(height: 20),
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('1. Create a free project at supabase.com', style: T.body()),
                  const SizedBox(height: 8),
                  Text('2. In the SQL editor, run supabase/schema.sql and then supabase/seed.sql', style: T.body()),
                  const SizedBox(height: 8),
                  Text('3. Authentication > Providers > Email: turn OFF "Confirm email"', style: T.body()),
                  const SizedBox(height: 8),
                  Text('4. Run the app with your project URL and anon key:', style: T.body()),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(10)),
                    child: SelectableText(
                      'flutter run \\\n  --dart-define=SUPABASE_URL=https://xxxx.supabase.co \\\n  --dart-define=SUPABASE_ANON_KEY=your-anon-key',
                      style: T.mono(Colors.white),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import 'admin_shell.dart';

/// Login -> role check -> dashboard. Only rows in the `admins` table get in.
class AdminGate extends ConsumerWidget {
  const AdminGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    return session.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(body: ErrorView(e)),
      data: (s) => s == null ? const AdminLoginScreen() : const _Authorized(),
    );
  }
}

class _Authorized extends ConsumerWidget {
  const _Authorized();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(adminProfileProvider);
    // Keep the dashboard on screen while the profile refreshes (a token refresh must not reset the page).
    return p.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(body: ErrorView(e, onRetry: () => ref.invalidate(adminProfileProvider))),
      data: (AdminProfile? a) {
        if (a == null) {
          return Scaffold(
            body: EmptyState(
              icon: Icons.lock_outline,
              title: 'No admin access',
              message: 'This account is not an administrator. Ask a Super Admin to add you.',
              action: AppButton('Log out', outlined: true, expand: false, onPressed: () => ref.read(repoProvider).signOut()),
            ),
          );
        }
        return AdminShell(profile: a);
      },
    );
  }
}

class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({super.key});
  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginState();
}

class _AdminLoginState extends ConsumerState<AdminLoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false, _hide = true;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).adminSignIn(_email.text, _pass.text);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final c = TextEditingController(text: _email.text);
    final key = GlobalKey<FormState>();
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text('Reset password', style: T.h3()),
        content: Form(
          key: key,
          child: SizedBox(
            width: 360,
            child: AppField(controller: c, label: 'Admin email', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress, validator: vEmail),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(ctx, c.text.trim());
            },
            child: const Text('Send reset link'),
          ),
        ],
      ),
    );
    c.dispose();
    if (email == null) return;
    try {
      await ref.read(repoProvider).sendPasswordReset(email);
      if (mounted) toast(context, 'If that email belongs to an admin, a reset link is on its way.');
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final formCard = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (!wide) ...[const Brand(), const SizedBox(height: 28)],
          Text('Admin sign in', style: T.h1()),
          const SizedBox(height: 6),
          Text('Use the email and password given to you by your Super Admin.', style: T.body(C.onSurfaceVariant)),
          const SizedBox(height: 24),
          AppField(controller: _email, label: 'Email', icon: Icons.mail_outline, keyboardType: TextInputType.emailAddress, validator: vEmail),
          const SizedBox(height: 16),
          AppField(
            controller: _pass,
            label: 'Password',
            icon: Icons.lock_outline,
            obscure: _hide,
            validator: (v) => vRequired(v, 'Password'),
            onSubmitted: (_) => _login(),
            suffix: IconButton(
              icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
          Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _forgot, child: const Text('Forgot password?'))),
          const SizedBox(height: 4),
          AppButton('Sign in', onPressed: _login, loading: _busy),
        ]),
      ),
    );

    return Scaffold(
      body: wide
          ? Row(children: [
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [C.primary, C.primaryContainer], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  ),
                  padding: const EdgeInsets.all(48),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Brand(light: true, size: 40),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Run every parking location\nfrom one dashboard.', style: T.display(Colors.white)),
                      const SizedBox(height: 16),
                      Text('Live slots, QR check-in and check-out, pricing and revenue.', style: T.bodyLg(C.onPrimaryContainer)),
                    ]),
                    Text('SmartPark Admin', style: T.small(C.onPrimaryContainer)),
                  ]),
                ),
              ),
              Expanded(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(32), child: formCard))),
            ])
          : SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: formCard))),
    );
  }
}

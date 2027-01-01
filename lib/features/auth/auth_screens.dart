import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/providers.dart';

/// Shared page frame for the auth screens.
class AuthFrame extends StatelessWidget {
  final String title, subtitle;
  final Widget child;
  final bool showBack;
  const AuthFrame({super.key, required this.title, required this.subtitle, required this.child, this.showBack = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: showBack ? AppBar(backgroundColor: C.bg) : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Brand(),
                const SizedBox(height: 28),
                Text(title, style: T.h1()),
                const SizedBox(height: 6),
                Text(subtitle, style: T.body(C.onSurfaceVariant)),
                const SizedBox(height: 24),
                child,
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class MobileField extends StatelessWidget {
  final TextEditingController controller;
  const MobileField({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => AppField(
        controller: controller,
        label: 'Mobile number',
        hint: '98765 43210',
        icon: Icons.phone_iphone,
        keyboardType: TextInputType.phone,
        validator: vMobile,
      );
}

// ------------------------------------------------------------------ login
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginState();
}

class _LoginState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _mobile = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false, _hide = true;

  @override
  void dispose() {
    _mobile.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).signIn(_mobile.text, _pass.text);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthFrame(
      title: 'Welcome back',
      subtitle: 'Log in with your mobile number to find and book parking.',
      child: Form(
        key: _form,
        child: Column(children: [
          MobileField(controller: _mobile),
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
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotScreen())),
              child: const Text('Forgot password?'),
            ),
          ),
          const SizedBox(height: 4),
          AppButton('Log in', onPressed: _login, loading: _busy),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('New to SmartPark?', style: T.body(C.onSurfaceVariant)),
            TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
              child: const Text('Create account'),
            ),
          ]),
        ]),
      ),
    );
  }
}

// --------------------------------------------------------------- register
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterState();
}

class _RegisterState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    for (final c in [_name, _mobile, _email, _pass, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _next() {
    if (!_form.currentState!.validate()) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OtpScreen(
          name: _name.text,
          mobile: _mobile.text,
          email: _email.text,
          password: _pass.text,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthFrame(
      showBack: true,
      title: 'Create your account',
      subtitle: 'It takes less than a minute.',
      child: Form(
        key: _form,
        child: Column(children: [
          AppField(
            controller: _name,
            label: 'Full name',
            icon: Icons.person_outline,
            capitalization: TextCapitalization.words,
            validator: (v) => vRequired(v, 'Name'),
          ),
          const SizedBox(height: 16),
          MobileField(controller: _mobile),
          const SizedBox(height: 16),
          AppField(
            controller: _email,
            label: 'Email address (optional)',
            hint: 'Used to reset your password',
            icon: Icons.mail_outline,
            keyboardType: TextInputType.emailAddress,
            validator: vEmailOptional,
          ),
          const SizedBox(height: 16),
          AppField(controller: _pass, label: 'Password', icon: Icons.lock_outline, obscure: true, validator: vPassword),
          const SizedBox(height: 16),
          AppField(
            controller: _confirm,
            label: 'Confirm password',
            icon: Icons.lock_outline,
            obscure: true,
            validator: (v) => v != _pass.text ? 'Passwords do not match' : null,
          ),
          const SizedBox(height: 24),
          AppButton('Continue', onPressed: _next),
        ]),
      ),
    );
  }
}

// -------------------------------------------------------------------- OTP
/// OTP verification is simulated: the code is generated on the device and shown on screen.
/// Replace [_send] with a real SMS provider (e.g. Supabase phone auth / MSG91) later.
class OtpScreen extends ConsumerStatefulWidget {
  final String name, mobile, email, password;
  const OtpScreen({super.key, required this.name, required this.mobile, required this.email, required this.password});
  @override
  ConsumerState<OtpScreen> createState() => _OtpState();
}

class _OtpState extends ConsumerState<OtpScreen> {
  final _code = TextEditingController();
  late String _otp;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _otp = _send();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String _send() => (Random().nextInt(900000) + 100000).toString();

  Future<void> _verify() async {
    if (_code.text.trim() != _otp) {
      toast(context, 'Incorrect OTP. Please try again.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(repoProvider).signUp(
            name: widget.name,
            mobile: widget.mobile,
            email: widget.email,
            password: widget.password,
          );
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) toast(context, errMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthFrame(
      showBack: true,
      title: 'Verify your number',
      subtitle: 'Enter the 6-digit code sent to +91 ${cleanMobile(widget.mobile)}.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: C.warningContainer, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            const Icon(Icons.sms_outlined, color: C.warning, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text('Demo mode: no SMS is sent. Your OTP is $_otp', style: T.body(C.warning))),
          ]),
        ),
        const SizedBox(height: 20),
        AppField(
          controller: _code,
          label: 'One-time password',
          icon: Icons.pin_outlined,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _verify(),
        ),
        const SizedBox(height: 20),
        AppButton('Verify and create account', onPressed: _verify, loading: _busy),
        Center(
          child: TextButton(
            onPressed: () => setState(() {
              _otp = _send();
              _code.clear();
            }),
            child: const Text('Resend code'),
          ),
        ),
      ]),
    );
  }
}

// ----------------------------------------------------------------- forgot
class ForgotScreen extends ConsumerStatefulWidget {
  const ForgotScreen({super.key});
  @override
  ConsumerState<ForgotScreen> createState() => _ForgotState();
}

class _ForgotState extends ConsumerState<ForgotScreen> {
  final _form = GlobalKey<FormState>();
  final _mobile = TextEditingController();
  bool _busy = false;
  String? _result;
  bool _ok = false;

  @override
  void dispose() {
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final repo = ref.read(repoProvider);
      final email = await repo.emailForMobile(_mobile.text);
      if (email == null || email.isEmpty) {
        _ok = false;
        _result = 'No email is saved for this number, so we cannot send a reset link. '
            'Please contact support or create a new account.';
      } else {
        await repo.sendPasswordReset(email);
        _ok = true;
        _result = 'A password reset link was sent to ${_mask(email)}.';
      }
    } catch (e) {
      _ok = false;
      _result = errMsg(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _mask(String e) {
    final p = e.split('@');
    if (p.length != 2 || p[0].length < 3) return e;
    return '${p[0].substring(0, 2)}***@${p[1]}';
  }

  @override
  Widget build(BuildContext context) {
    return AuthFrame(
      showBack: true,
      title: 'Forgot password',
      subtitle: 'Enter your mobile number and we will email you a reset link.',
      child: Form(
        key: _form,
        child: Column(children: [
          MobileField(controller: _mobile),
          const SizedBox(height: 20),
          AppButton('Send reset link', onPressed: _submit, loading: _busy),
          if (_result != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _ok ? C.successContainer : C.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(_result!, style: T.body(_ok ? C.success : C.error)),
            ),
          ],
        ]),
      ),
    );
  }
}

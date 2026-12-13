import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/eye_logo.dart';
import '../shell/main_shell.dart';
import 'auth_service.dart';

enum AuthMode { signIn, signUp }

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _emailFocus = FocusNode();
  final _passFocus = FocusNode();
  final _confirmFocus = FocusNode();

  AuthMode _mode = AuthMode.signIn;
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  bool get _isSignIn => _mode == AuthMode.signIn;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    _emailFocus.dispose();
    _passFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  // ---------- validators ----------
  String? _validateName(String? v) {
    if (_isSignIn) return null;
    if (v == null || v.trim().length < 2) return 'Please enter your full name.';
    return null;
  }

  String? _validateEmail(String? v) {
    final value = v?.trim() ?? '';
    if (value.isEmpty) return 'Please enter your email address.';
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);
    return ok ? null : 'Enter a valid email address.';
  }

  String? _validatePassword(String? v) {
    if (v == null || v.isEmpty) return 'Please enter your password.';
    if (!_isSignIn && v.length < 8) return 'Password must be at least 8 characters.';
    return null;
  }

  String? _validateConfirm(String? v) {
    if (_isSignIn) return null;
    if (v != _passCtrl.text) return 'Passwords do not match.';
    return null;
  }

  // ---------- actions ----------
  void _toggleMode() {
    setState(() {
      _mode = _isSignIn ? AuthMode.signUp : AuthMode.signIn;
      _error = null;
      _formKey.currentState?.reset();
    });
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      setState(() => _error = 'Please fix the highlighted fields.');
      return;
    }
    await _run(() async {
      if (_isSignIn) {
        await AuthService.instance.signInWithEmail(_emailCtrl.text, _passCtrl.text);
      } else {
        await AuthService.instance
            .signUpWithEmail(_nameCtrl.text, _emailCtrl.text, _passCtrl.text);
      }
      return true;
    });
  }

  Future<void> _google() async {
    FocusScope.of(context).unfocus();
    await _run(() => AuthService.instance.signInWithGoogle());
  }

  /// [action] returns false when the user cancelled (no navigation).
  Future<void> _run(Future<bool> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ok = await action();
      if (!mounted) return;
      if (ok) {
        HapticFeedback.lightImpact();
        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const MainShell()));
        return;
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Something went wrong. Please try again.');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _forgotPassword() async {
    final ctrl = TextEditingController(text: _emailCtrl.text.trim());
    final formKey = GlobalKey<FormState>();
    final sent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Reset password'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Enter your email and we will send you a reset link.'),
              const SizedBox(height: 16),
              TextFormField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email address'),
                validator: _validateEmail,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await AuthService.instance.sendPasswordReset(ctrl.text);
                if (ctx.mounted) Navigator.pop(ctx, true);
              } on AuthException catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx)
                      .showSnackBar(SnackBar(content: Text(e.message)));
                }
              }
            },
            child: const Text('Send link'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reset link sent. Check your email.')));
    }
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const ExcludeSemantics(
                        child: Center(child: EyeLogo(width: 110, scan: 0.5))),
                    const SizedBox(height: 20),
                    Semantics(
                      header: true,
                      child: Text(
                        _isSignIn ? 'Welcome back' : 'Create account',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineLarge,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isSignIn
                          ? 'Sign in to continue to AccessVision AI.'
                          : 'Join AccessVision AI to get started.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 28),

                    if (_error != null) ...[
                      Semantics(
                        liveRegion: true,
                        container: true,
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.12),
                            border: Border.all(color: AppColors.error, width: 2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline, color: AppColors.error),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text('Error: $_error',
                                    style: const TextStyle(
                                        fontSize: 17, color: AppColors.error)),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (!_isSignIn) ...[
                      TextFormField(
                        controller: _nameCtrl,
                        enabled: !_loading,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: _validateName,
                        onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                      ),
                      const SizedBox(height: 16),
                    ],

                    TextFormField(
                      controller: _emailCtrl,
                      focusNode: _emailFocus,
                      enabled: !_loading,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: _validateEmail,
                      onFieldSubmitted: (_) => _passFocus.requestFocus(),
                    ),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _passCtrl,
                      focusNode: _passFocus,
                      enabled: !_loading,
                      obscureText: _obscure,
                      textInputAction:
                      _isSignIn ? TextInputAction.done : TextInputAction.next,
                      autofillHints: [
                        _isSignIn ? AutofillHints.password : AutofillHints.newPassword
                      ],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: _isSignIn ? null : 'At least 8 characters',
                        helperStyle: const TextStyle(
                            fontSize: 15, color: AppColors.textMuted),
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _obscure ? 'Show password' : 'Hide password',
                          iconSize: 28,
                          icon: Icon(_obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: _validatePassword,
                      onFieldSubmitted: (_) =>
                      _isSignIn ? _submit() : _confirmFocus.requestFocus(),
                    ),

                    if (!_isSignIn) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _confirmCtrl,
                        focusNode: _confirmFocus,
                        enabled: !_loading,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        decoration: const InputDecoration(
                          labelText: 'Confirm password',
                          prefixIcon: Icon(Icons.lock_outline),
                        ),
                        validator: _validateConfirm,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                    ],

                    if (_isSignIn)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _loading ? null : _forgotPassword,
                          child: const Text('Forgot password?'),
                        ),
                      )
                    else
                      const SizedBox(height: 12),

                    const SizedBox(height: 8),
                    Semantics(
                      button: true,
                      label: _loading
                          ? 'Please wait'
                          : (_isSignIn ? 'Sign in' : 'Create account'),
                      child: ExcludeSemantics(
                        child: FilledButton(
                          onPressed: _loading ? null : _submit,
                          child: _loading
                              ? const SizedBox(
                              height: 26,
                              width: 26,
                              child: CircularProgressIndicator(
                                  strokeWidth: 3.5, color: AppColors.onPrimary))
                              : Text(_isSignIn ? 'Sign in' : 'Create account'),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                    Row(children: const [
                      Expanded(child: Divider(color: AppColors.border, thickness: 1.5)),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 14),
                        child: Text('or',
                            style: TextStyle(fontSize: 17, color: AppColors.textMuted)),
                      ),
                      Expanded(child: Divider(color: AppColors.border, thickness: 1.5)),
                    ]),
                    const SizedBox(height: 24),

                    Semantics(
                      button: true,
                      label: 'Continue with Google',
                      child: ExcludeSemantics(
                        child: OutlinedButton.icon(
                          onPressed: _loading ? null : _google,
                          icon: Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                                color: Colors.white, shape: BoxShape.circle),
                            child: const Text('G',
                                style: TextStyle(
                                    color: Color(0xFF4285F4),
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18)),
                          ),
                          label: const Text('Continue with Google'),
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            _isSignIn
                                ? "Don't have an account?"
                                : 'Already have an account?',
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: _loading ? null : _toggleMode,
                          child: Text(_isSignIn ? 'Sign up' : 'Sign in'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
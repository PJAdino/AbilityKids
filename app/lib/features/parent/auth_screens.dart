import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/api/auth_api.dart';
import '../../data/auth/session.dart';
import '../../shared/guide.dart';
import '../../shared/scene_background.dart';

/// Shared frame for the grown-up account screens: calm, readable, one task per screen.
class _AuthFrame extends StatelessWidget {
  const _AuthFrame({required this.title, required this.children, this.back});

  final String title;
  final List<Widget> children;
  final String? back;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: back == null
          ? null
          : AppBar(leading: BackButton(onPressed: () => context.go(back!))),
      body: SceneBackground(
        scene: Scene.meadow,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.all(AkSizes.pagePadding),
                children: [
                  Text(title, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 16),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small banner: this build is for testing only (README, docs/03 §3).
class TestBuildNotice extends StatelessWidget {
  const TestBuildNotice({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AkColors.sunshine.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          'Test version: please use test details only, not real children\'s information.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String? message;

  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(message!, key: const ValueKey('form-error'), style: TextStyle(color: Colors.red.shade800)),
        );
}

// ---------------------------------------------------------------------------

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SceneBackground(
        scene: Scene.savanna,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: [
                  const GuideBuddy(size: 150),
                  const SizedBox(height: 16),
                  Text('AbilityKids', style: text.displayMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Playful learning for young children, at their own pace. Works without internet.',
                    style: text.titleMedium!.copyWith(color: AkColors.inkSoft),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      key: const ValueKey('get-started'),
                      onPressed: () => context.go('/consent'),
                      child: const Text('Get started'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      key: const ValueKey('have-account'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 56)),
                      onPressed: () => context.go('/login'),
                      child: const Text('I have an account'),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Testers skip sign-up; everything stays on this phone (sync_status.dart).
                  TextButton.icon(
                    key: const ValueKey('try-without-account'),
                    style: TextButton.styleFrom(minimumSize: const Size(64, 56)),
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    label: Text(session.testMode ? 'Back to test mode' : 'Try without an account'),
                    onPressed: () async {
                      await session.startTestMode();
                      if (context.mounted) context.go('/parent');
                    },
                  ),
                  Text(
                    'Test mode: progress stays on this phone.',
                    style: text.bodySmall!.copyWith(color: AkColors.inkSoft),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  const TestBuildNotice(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Plain-language privacy notice and consent (docs/03: verifiable parental
/// consent, data minimisation). The parent must confirm both boxes.
class ConsentScreen extends StatefulWidget {
  const ConsentScreen({super.key});

  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<ConsentScreen> {
  bool _guardian = false;
  bool _agree = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget point(String title, String body) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(title, style: text.titleMedium), Text(body, style: text.bodyMedium)],
          ),
        );
    return _AuthFrame(
      title: 'Before you start',
      back: '/welcome',
      children: [
        const TestBuildNotice(),
        const SizedBox(height: 16),
        point('What we keep', "Your email and a protected password. For each child: a nickname, an age range "
            '(like 3–4) and an animal picture. What they play, and how much help they needed.'),
        point('What we never collect', "Real names, birthdays, photos, location, or what your child taps on the "
            "Talk board. No ads, no tracking, no selling data."),
        point('Why', 'To adapt the activities to your child and show you their progress. Play is stored on this '
            'phone and backed up to our server so you don\'t lose it.'),
        point('Your control', 'You can change settings, delete a child, or delete your account and all data at '
            'any time from the grown-ups area.'),
        const SizedBox(height: 4),
        CheckboxListTile(
          key: const ValueKey('consent-guardian'),
          contentPadding: EdgeInsets.zero,
          value: _guardian,
          onChanged: (v) => setState(() => _guardian = v ?? false),
          title: const Text("I'm 18 or older and I'm the parent or guardian of the children I add."),
        ),
        CheckboxListTile(
          key: const ValueKey('consent-agree'),
          contentPadding: EdgeInsets.zero,
          value: _agree,
          onChanged: (v) => setState(() => _agree = v ?? false),
          title: const Text('I have read this notice and agree.'),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('consent-continue'),
          onPressed: _guardian && _agree ? () => context.go('/register') : null,
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _show = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = _email.text.trim();
    try {
      await ref.read(sessionProvider).register(email, _password.text);
      if (mounted) context.go('/verify?email=${Uri.encodeComponent(email)}');
    } on ApiException catch (e) {
      setState(() => _error = e.friendly);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: 'Create your account',
      back: '/consent',
      children: [
        Form(
          key: _form,
          child: Column(
            children: [
              TextFormField(
                key: const ValueKey('email'),
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                validator: (v) => (v ?? '').contains('@') ? null : 'Enter your email address',
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('password'),
                controller: _password,
                obscureText: !_show,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'Password (at least 10 characters)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _show ? 'Hide password' : 'Show password',
                    icon: Icon(_show ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
                validator: (v) => (v ?? '').length >= 10 ? null : 'Use at least 10 characters',
              ),
            ],
          ),
        ),
        _ErrorText(_error),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('register-submit'),
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3)) : const Text('Create account'),
        ),
      ],
    );
  }
}

class VerifyScreen extends ConsumerStatefulWidget {
  const VerifyScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from the email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final signedIn = await ref.read(sessionProvider).verify(widget.email, code);
      // Signed in → the router moves on by itself. Otherwise, log in.
      if (!signedIn && mounted) context.go('/login?email=${Uri.encodeComponent(widget.email)}&verified=1');
    } on ApiException catch (e) {
      setState(() => _error = e.friendly);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await ref.read(sessionProvider).resend(widget.email);
      setState(() => _info = 'A new code is on its way.');
    } on ApiException catch (e) {
      setState(() => _error = e.friendly);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: 'Check your email',
      back: '/welcome',
      children: [
        Text('We sent a 6-digit code to ${widget.email}.', style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('code'),
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          autofillHints: const [AutofillHints.oneTimeCode],
          style: Theme.of(context).textTheme.headlineMedium!.copyWith(letterSpacing: 8),
          textAlign: TextAlign.center,
          decoration: const InputDecoration(border: OutlineInputBorder(), counterText: ''),
        ),
        _ErrorText(_error),
        if (_info != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_info!)),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('verify-submit'),
          onPressed: _busy ? null : _submit,
          child: const Text('Confirm'),
        ),
        TextButton(key: const ValueKey('resend'), onPressed: _resend, child: const Text('Send a new code')),
      ],
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.email, this.justVerified = false});

  final String? email;
  final bool justVerified;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  late final _email = TextEditingController(text: widget.email ?? '');
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider).login(email, _password.text);
    } on ApiException catch (e) {
      if (e.code == 'email_not_verified' && mounted) {
        context.go('/verify?email=${Uri.encodeComponent(email)}');
        return;
      }
      setState(() => _error = e.friendly);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthFrame(
      title: 'Log in',
      back: '/welcome',
      children: [
        if (widget.justVerified)
          const Padding(padding: EdgeInsets.only(bottom: 12), child: Text('Email confirmed. Please log in.')),
        TextField(
          key: const ValueKey('email'),
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('password'),
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
          onSubmitted: (_) => _submit(),
        ),
        _ErrorText(_error),
        const SizedBox(height: 20),
        FilledButton(
          key: const ValueKey('login-submit'),
          onPressed: _busy ? null : _submit,
          child: const Text('Log in'),
        ),
      ],
    );
  }
}

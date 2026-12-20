import 'package:flutter/material.dart';

import '../../data/app_store.dart';
import '../store_scope.dart';
import '../widgets/brand.dart';

/// Sign up and log in. Accounts live on this device (see README for the
/// server option); each account keeps its own progress.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  late bool _signUp;
  final _email = TextEditingController();
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  bool _init = false;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit(AppStore store) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_signUp) {
        if (_password.text != _confirm.text) {
          throw AuthException('Passwords do not match.');
        }
        await store.signUp(
          email: _email.text,
          name: _name.text,
          password: _password.text,
        );
      } else {
        await store.logIn(_email.text, _password.text);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on SubmissionException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.store;
    if (!_init) {
      _init = true;
      _signUp = store.auth.accounts.isEmpty;
      if (store.legacyProfile != null) _name.text = store.legacyProfile!.name;
    }
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 900;
            final form = _form(context, store, t, wide);
            if (!wide) return form;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: box.maxHeight - 32,
                        ),
                        child: const BrandHero(),
                      ),
                    ),
                  ),
                ),
                Expanded(child: form),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _form(BuildContext context, AppStore store, ThemeData t, bool wide) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!wide) ...[
                  const BrandHero(compact: true),
                  const SizedBox(height: 24),
                ],
                Text(
                  _signUp ? 'Create your account' : 'Welcome back',
                  style: t.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _signUp
                      ? 'Free to use. Your progress stays on this device.'
                      : 'Log in to pick up where you left off.',
                  style: t.textTheme.bodyMedium?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Log in')),
                    ButtonSegment(value: true, label: Text('Sign up')),
                  ],
                  selected: {_signUp},
                  onSelectionChanged: (s) => setState(() {
                    _signUp = s.first;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 16),
                if (store.hasLegacyData && store.auth.accounts.isEmpty)
                  Card(
                    color: t.colorScheme.secondaryContainer,
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'Your earlier progress on this device '
                        'will be moved into the account you create.',
                      ),
                    ),
                  ),
                if (_signUp) ...[
                  TextField(
                    controller: _name,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: _obscure,
                  autofillHints: [
                    _signUp
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  textInputAction: _signUp
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onSubmitted: (_) => _signUp ? null : _submit(store),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: _signUp
                        ? 'At least 8 characters, with a letter and a number'
                        : null,
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
                if (_signUp) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirm,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(store),
                    decoration: const InputDecoration(
                      labelText: 'Confirm password',
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: TextStyle(color: t.colorScheme.error),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : () => _submit(store),
                  child: _busy
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_signUp ? 'Create account' : 'Log in'),
                ),
                const SizedBox(height: 16),
                Text(
                  'Your account and progress are stored on this device '
                  'and protected with a hashed password. Use Progress → '
                  'Backup to move your progress to another device.',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

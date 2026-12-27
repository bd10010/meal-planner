import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';

/// More → Account (5b, D-272, D-277): Continue with Google, who's signed
/// in, Sign out. Nothing is shared yet; 5c and 5d use the account.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AccountException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = 'Something went wrong ($e). Try again.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final repo = ref.watch(accountRepositoryProvider);
    final user = ref.watch(accountUserProvider).value;
    final me = ref.watch(meProfileProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (user == null) ...[
            Text('Sign in', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
              'An account lets you plan and shop together with someone, '
              'and share recipes with friends. Those come next; for now, '
              'signing in sets up your account.',
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.login),
              label: const Text('Continue with Google'),
              onPressed: !repo.available || _busy
                  ? null
                  : () => _run(() async {
                      await repo.signIn();
                    }),
            ),
            if (!repo.available) ...[
              const SizedBox(height: 8),
              Text(
                "Accounts aren't available right now. Everything else works "
                'as usual.',
                style: TextStyle(color: muted),
              ),
            ],
          ] else ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(child: Text(_initial(me, user))),
              title: Text(me?.displayName ?? user.name ?? 'Signed in'),
              subtitle: Text(user.email ?? 'Signed in with Google'),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: _busy ? null : () => _run(repo.signOut),
              child: const Text('Sign out'),
            ),
          ],
          if (_busy) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
          ],
          if (_error case final error?) ...[
            const SizedBox(height: 16),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'Your recipes, plans, pantry, food log and weight stay on this '
            'phone. Only what you choose to share goes online.',
            style: TextStyle(color: muted),
          ),
        ],
      ),
    );
  }

  static String _initial(Profile? me, AccountUser user) {
    final name = (me?.displayName ?? user.name ?? user.email ?? '?').trim();
    return name.isEmpty ? '?' : name.characters.first.toUpperCase();
  }
}

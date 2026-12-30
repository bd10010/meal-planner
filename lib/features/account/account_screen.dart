import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../domain/sharing/social.dart';
import '../common/sheets.dart';
import '../common/snack.dart';
import '../library/social_parts.dart';
import '../library/social_providers.dart';
import '../plan/shared/shared_parts.dart' show SignInNote;
import 'share_prices.dart';

/// More → Account (5b, D-272, D-277): Continue with Google, who's signed
/// in, Sign out. Shared plans (5c-1) use the account.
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
              'An account lets you plan meals together with friends or '
              'housemates (Plan → Shared), and look through each other\'s '
              'recipes (Library → Home and Friends).',
            ),
            const SizedBox(height: 12),
            const SignInNote(),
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
            const _UsernameTile(),
            const _PrivateSwitch(),
            const SharePricesSwitch(),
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
            'Your food log and weight always stay on this phone, and so do '
            'your plans and pantry unless you share them. Recipes set to '
            'Only me stay here too, and so do your receipts, apart from the '
            'food prices above.',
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

/// Your username (D-305); a tap changes it. Not shown until the server
/// has said what it is: the switch below says why it hasn't.
class _UsernameTile extends ConsumerWidget {
  const _UsernameTile();

  Future<void> _change(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final changed = await showAppSheet<String>(
      context,
      scrollControlled: true,
      builder: (_) => _UsernameSheet(current: current),
    );
    if (changed == null || !context.mounted) return;
    refreshFriends(ref);
    showSnackOn(messenger, "You're @$changed now");
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final username = ref.watch(myFriendsProvider).value?.username;
    if (username == null) return const SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Username'),
      subtitle: Text('@$username'),
      trailing: const Icon(Icons.edit_outlined),
      onTap: () => _change(context, ref, username),
    );
  }
}

/// Changes the username; closes with the new one. A taken one is said in
/// place, so another can be tried at once.
class _UsernameSheet extends ConsumerStatefulWidget {
  const _UsernameSheet({required this.current});

  final String current;

  @override
  ConsumerState<_UsernameSheet> createState() => _UsernameSheetState();
}

class _UsernameSheetState extends ConsumerState<_UsernameSheet> {
  late final _name = TextEditingController(text: widget.current);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final wanted = _name.text;
    if (wanted == widget.current) return Navigator.pop(context);
    if (usernameProblem(wanted) case final problem?) {
      return setState(() => _error = problem);
    }
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return Navigator.pop(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await social.setUsername(wanted);
      if (mounted) Navigator.pop(context, saved);
    } on SocialException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  /// Keeps what a username can have, and the cursor where it was.
  static TextEditingValue _tidy(TextEditingValue _, TextEditingValue next) {
    final text = typedUsername(next.text);
    final at = next.selection.end < 0
        ? text.length
        : typedUsername(next.text.substring(0, next.selection.end)).length;
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: at),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SheetScaffold(
      title: 'Username',
      avoidKeyboard: true,
      actions: [
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Save'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 8),
          Text(
            'Only you have it, so friends can find you and tell you from '
            'someone with the same name.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            readOnly: _busy,
            inputFormatters: [TextInputFormatter.withFunction(_tidy)],
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _busy ? null : _save(),
            decoration: InputDecoration(
              prefixText: '@',
              helperText: 'Letters, numbers and _',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Private account" (5d, D-301): at most friends see your recipes. The
/// server has the switch, so it needs to be online.
class _PrivateSwitch extends ConsumerStatefulWidget {
  const _PrivateSwitch();

  @override
  ConsumerState<_PrivateSwitch> createState() => _PrivateSwitchState();
}

class _PrivateSwitchState extends ConsumerState<_PrivateSwitch> {
  /// What was just picked, until the server's answer is in.
  bool? _picked;

  Future<void> _set(bool on) async {
    final social = ref.read(socialRepositoryProvider);
    if (social == null) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _picked = on);
    await trySocial(messenger, () => social.setPrivate(on));
    if (!mounted) return;
    ref.invalidate(myFriendsProvider);
    try {
      await ref.read(myFriendsProvider.future);
    } on Object {
      // Shown as it was.
    }
    if (mounted) setState(() => _picked = null);
  }

  @override
  Widget build(BuildContext context) {
    final mine = ref.watch(myFriendsProvider);
    final on = _picked ?? mine.value?.isPrivate;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Private account'),
      subtitle: Text(
        on == null
            ? mine.hasError
                  ? '${mine.error}'
                  : 'Loading…'
            : on
            ? 'Only friends can see your recipes'
            : 'Everyone who uses the app can see your recipes',
      ),
      value: on ?? false,
      onChanged: on == null || _picked != null ? null : _set,
    );
  }
}

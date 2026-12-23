import 'package:flutter/material.dart';

import '../auth_gate.dart' show Welcome, googleSignIn;
import '../data/accounts.dart';
import '../data/format.dart';
import '../parent/parent_app.dart' show ParentSignIn;
import '../theme.dart';

// Opens a saved account, or its login if the sign-in has ended.
Future<void> openAccount(BuildContext context, SavedAccount a) async {
  final nav = Navigator.of(context, rootNavigator: true);
  final say = ScaffoldMessenger.maybeOf(context);
  switch (await Accounts.open(a)) {
    case Switched.yes:
      break;
    case Switched.offline:
      say?.showSnackBar(const SnackBar(content: Text('Couldn’t switch. Check your internet and try again.')));
    case Switched.loginAgain:
      if (a.parent) {
        nav.push(MaterialPageRoute(builder: (_) => const ParentSignIn()));
      } else {
        await googleSignIn(hint: a.sub).catchError((_) => say?.showSnackBar(const SnackBar(content: Text('Sign-in failed. Please try again.'))));
      }
  }
}

class _Face extends StatelessWidget {
  const _Face(this.account);
  final SavedAccount account;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 18,
    backgroundColor: C.brandSoft,
    child: account.parent
        ? Icon(Icons.phone_iphone_rounded, size: 18, color: C.brand)
        : Text(
            initials(account.name),
            style: TextStyle(color: C.brand, fontSize: 13, fontWeight: FontWeight.w700),
          ),
  );
}

// The other accounts on this phone, one tap to open, and Add account.
class AccountRows extends StatefulWidget {
  const AccountRows({super.key});

  @override
  State<AccountRows> createState() => _AccountRowsState();
}

class _AccountRowsState extends State<AccountRows> {
  List<SavedAccount> accounts = [];
  String? opening;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final got = await Accounts.others(currentUserId());
    if (mounted) setState(() => accounts = got);
  }

  Future<void> _open(SavedAccount a) async {
    setState(() => opening = a.id);
    await openAccount(context, a);
    if (mounted) setState(() => opening = null);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final a in accounts)
        ListTile(
          leading: _Face(a),
          title: Text(
            a.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(a.session == null ? 'Log in again' : a.sub, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: opening == a.id
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : IconButton(
                  tooltip: 'Remove from this phone',
                  icon: const Icon(Icons.close_rounded, size: 18, color: C.text3),
                  onPressed: () async {
                    await Accounts.remove(a);
                    await _load();
                  },
                ),
          onTap: opening == null ? () => _open(a) : null,
        ),
      ListTile(
        leading: const SizedBox(width: 36, child: Icon(Icons.add_rounded)),
        title: const Text('Add account'),
        onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => const _AddAccount())),
      ),
    ],
  );
}

// The welcome screen again, over the open app: whoever logs in here opens
// next, and the account that was open stays saved.
class _AddAccount extends StatefulWidget {
  const _AddAccount();

  @override
  State<_AddAccount> createState() => _AddAccountState();
}

class _AddAccountState extends State<_AddAccount> {
  String error = '';

  @override
  Widget build(BuildContext context) => Welcome(
    adding: true,
    error: error,
    onSignIn: () {
      setState(() => error = '');
      googleSignIn().catchError((_) {
        if (mounted) setState(() => error = 'Sign-in failed. Please try again.');
      });
    },
  );
}

// On the welcome screen: who else is still signed in on this phone.
class SavedAccounts extends StatefulWidget {
  const SavedAccounts({super.key});

  @override
  State<SavedAccounts> createState() => _SavedAccountsState();
}

class _SavedAccountsState extends State<SavedAccounts> {
  List<SavedAccount> accounts = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    Accounts.others(currentUserId()).then((l) => mounted ? setState(() => accounts = l.take(3).toList()) : null);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final a in accounts)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: Colors.white.withValues(alpha: 0.12),
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              leading: _Face(a),
              title: Text(
                'Continue as ${a.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
              ),
              onTap: busy
                  ? null
                  : () async {
                      setState(() => busy = true);
                      await openAccount(context, a);
                      if (mounted) setState(() => busy = false);
                    },
            ),
          ),
        ),
    ],
  );
}

// Where there's no account page (waiting for approval): the same rows, and
// Sign out.
void showAccounts(BuildContext context, VoidCallback onSignOut, {VoidCallback? onEdit}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: C.surface,
  builder: (sheet) => SafeArea(
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AccountRows(),
          const Divider(),
          if (onEdit != null)
            ListTile(
              leading: const SizedBox(width: 36, child: Icon(Icons.edit_outlined)),
              title: const Text('Change my details'),
              onTap: () {
                Navigator.pop(sheet);
                onEdit();
              },
            ),
          ListTile(
            leading: const SizedBox(width: 36, child: Icon(Icons.logout_rounded)),
            title: const Text('Sign out'),
            onTap: () {
              Navigator.pop(sheet);
              onSignOut();
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  ),
);

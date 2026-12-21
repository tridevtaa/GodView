import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../theme.dart';

// Two-step login for this session: 'ok', 'code' (they've set it up; this
// session still needs the code) or 'setup' (an owner or Godview admin who
// must set it up first). If the setup check fails, let them in: the
// database still asks for the second step from anyone who has set it up.
Future<String> twoStepState() async {
  final aal = db.auth.mfa.getAuthenticatorAssuranceLevel();
  if (aal.currentLevel == AuthenticatorAssuranceLevels.aal2) return 'ok';
  if (aal.nextLevel == AuthenticatorAssuranceLevels.aal2) return 'code';
  try {
    return await db.rpc('two_step_required') == true ? 'setup' : 'ok';
  } catch (_) {
    return 'ok';
  }
}

// After Google sign-in. 'code': the 6-digit code from their authenticator
// app. 'setup': add Godview to the authenticator app on this phone (or type
// the key), then a code to finish. Either way the session then counts as
// two-step (aal2).
class TwoStep extends StatefulWidget {
  const TwoStep({super.key, required this.mode, required this.onDone, required this.onSignOut});
  final String mode;
  final VoidCallback onDone;
  final VoidCallback onSignOut;

  @override
  State<TwoStep> createState() => _TwoStepState();
}

class _TwoStepState extends State<TwoStep> {
  final code = TextEditingController();
  String? factorId, secret, uri;
  bool busy = false;
  String error = '';

  bool get setup => widget.mode == 'setup';

  @override
  void initState() {
    super.initState();
    if (setup) _enroll();
  }

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> _enroll() async {
    try {
      // An earlier setup left unfinished would block a new one.
      final list = await db.auth.mfa.listFactors();
      for (final f in list.all) {
        if (f.factorType == FactorType.totp && f.status != FactorStatus.verified) await db.auth.mfa.unenroll(f.id);
      }
      final res = await db.auth.mfa.enroll(factorType: FactorType.totp, issuer: 'Godview', friendlyName: 'Authenticator app');
      if (!mounted) return;
      setState(() {
        factorId = res.id;
        secret = res.totp?.secret;
        uri = res.totp?.uri;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t start the setup. Check your internet and try again.');
    }
  }

  Future<void> _verify() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      var id = factorId;
      if (id == null) {
        final list = await db.auth.mfa.listFactors();
        id = list.totp.where((f) => f.status == FactorStatus.verified).firstOrNull?.id;
      }
      if (id == null) throw 'none';
      await db.auth.mfa.challengeAndVerify(factorId: id, code: code.text);
      widget.onDone();
    } catch (_) {
      if (!mounted) return;
      code.clear();
      setState(() {
        busy = false;
        error = 'That code didn’t work. Use the newest code in the app and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = (secret ?? '').replaceAllMapped(RegExp(r'.{4}'), (m) => '${m[0]} ').trim();
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(28, 56, 28, 28), children: [
          Text(setup ? 'Protect your account' : 'Two-step login', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
          const SizedBox(height: 8),
          Text(
            setup
                ? 'Owners sign in with a second step: a code from an authenticator app, like Google Authenticator. Add Godview to the app, then type the code it shows.'
                : 'Type the 6-digit code from your authenticator app.',
            style: const TextStyle(color: C.text3, height: 1.4),
          ),
          if (setup) ...[
            const SizedBox(height: 22),
            if (uri == null && error.isEmpty) const Text('Getting ready…', style: TextStyle(color: C.text3)),
            if (uri != null) ...[
              FilledButton.tonal(
                onPressed: () => launchUrl(Uri.parse(uri!), mode: LaunchMode.externalApplication),
                child: const Text('Add to authenticator app'),
              ),
              const SizedBox(height: 14),
              const Text('Or enter this key in the app:', style: TextStyle(fontSize: 13, color: C.text3)),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: SelectableText(key, style: const TextStyle(fontFamily: 'Menlo', fontSize: 13, letterSpacing: 0.5))),
                IconButton(
                  tooltip: 'Copy the key',
                  onPressed: () => Clipboard.setData(ClipboardData(text: secret!)),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ]),
            ],
          ],
          const SizedBox(height: 22),
          TextField(
            controller: code,
            autofocus: !setup,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            textAlign: TextAlign.center,
            maxLength: 6,
            style: const TextStyle(fontSize: 22, letterSpacing: 6),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(hintText: '123456', counterText: ''),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => code.text.length == 6 && !busy ? _verify() : null,
          ),
          if (error.isNotEmpty) ...[const SizedBox(height: 12), Text(error, style: const TextStyle(color: C.danger, fontSize: 13))],
          const SizedBox(height: 18),
          FilledButton(
            onPressed: code.text.length == 6 && !busy && (!setup || factorId != null) ? _verify : null,
            child: Text(busy ? 'Checking…' : setup ? 'Finish setup' : 'Continue'),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: widget.onSignOut, child: const Text('Sign out')),
        ]),
      ),
    );
  }
}

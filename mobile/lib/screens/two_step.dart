import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  if (aal.currentLevel == AuthenticatorAssuranceLevels.aal2) {
    // Signed in before devices were remembered: from now on it is.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_deviceKey) == null) await rememberDevice();
    return 'ok';
  }
  if (aal.nextLevel == AuthenticatorAssuranceLevels.aal2) return await _deviceKnown() ? 'ok' : 'code';
  Future<String> ask() async => await db.rpc('two_step_required') == true ? 'setup' : 'ok';
  try {
    return await ask();
  } catch (_) {
    // Opened after a while, the saved sign-in may have expired: renew it
    // and ask again.
    try {
      await db.auth.refreshSession();
      return await ask();
    } catch (_) {
      return 'ok';
    }
  }
}

// The code is asked once on each phone. After it, the database gives the
// phone a key of its own, kept past signing out; shown again after the next
// Google sign-in, it stands in for the code.
String get _deviceKey => 'godview.device.${db.auth.currentUser?.id}';

Future<bool> _deviceKnown() async {
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString(_deviceKey);
  if (saved == null) return false;
  Future<bool> ask() async => await db.rpc('use_trusted_device', params: {'p_key': saved}) == true;
  bool known;
  try {
    known = await ask();
  } catch (_) {
    // The saved sign-in may have expired: renew it and ask again. Offline
    // is not "forgotten": the gate offers to try again.
    await db.auth.refreshSession();
    known = await ask();
  }
  if (!known) await prefs.remove(_deviceKey);
  return known;
}

// Never in the way of signing in: if it can't be saved, the code is asked
// again next time.
Future<void> rememberDevice() async {
  try {
    final key = await db.rpc('trust_device').timeout(const Duration(seconds: 6));
    if (key is String) await (await SharedPreferences.getInstance()).setString(_deviceKey, key);
  } catch (_) {}
}

// After Google sign-in. 'code': the 6-digit code from their authenticator
// app. 'setup': add Godview to the authenticator app on this phone (or type
// the key), then a code to finish. Either way the session then counts as
// two-step (aal2).
class TwoStep extends StatefulWidget {
  const TwoStep({super.key, required this.mode, required this.onDone, required this.onSignOut, this.sample});
  final String mode;
  // Previews only: an otpauth link to show without setting one up.
  @visibleForTesting
  final String? sample;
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
    if (widget.sample != null) {
      factorId = 'sample';
      uri = widget.sample;
      secret = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    } else if (setup) {
      _enroll();
    }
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
      await rememberDevice();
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
                : 'Type the 6-digit code from your authenticator app. You only need it once on this phone.',
            style: const TextStyle(color: C.text3, height: 1.4),
          ),
          if (setup) ...[
            const SizedBox(height: 22),
            if (uri == null && error.isEmpty) const Text('Getting ready…', style: TextStyle(color: C.text3)),
            if (uri != null) ...[
              // Scan with the authenticator on another phone or tablet, or
              // add it straight to the one on this phone.
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: C.border)),
                  child: QrImageView(data: uri!, size: 176, padding: EdgeInsets.zero, eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: C.text), dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: C.text)),
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () => launchUrl(Uri.parse(uri!), mode: LaunchMode.externalApplication),
                child: const Text('Open the authenticator app'),
              ),
              const SizedBox(height: 14),
              const Text('Or enter this key in the app. Added Godview before? Use this new one.', style: TextStyle(fontSize: 13, color: C.text3)),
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

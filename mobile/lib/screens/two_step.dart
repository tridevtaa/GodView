import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/api.dart';
import '../theme.dart';
import '../widgets/access_panel.dart';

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
  final focus = FocusNode();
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
    focus.dispose();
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

  bool get ready => !busy && code.text.length == 6 && (!setup || factorId != null);

  Future<void> _verify() async {
    if (!ready) return;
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
      if (mounted) widget.onDone();
    } catch (_) {
      if (!mounted) return;
      code.clear();
      focus.requestFocus();
      setState(() {
        busy = false;
        error = 'That code didn’t work. Use the newest code in the app and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = (secret ?? '').replaceAllMapped(RegExp(r'.{4}'), (m) => '${m[0]} ').trim();
    return AccessPanel(
      compact: setup,
      icon: Icons.lock_outline_rounded,
      title: setup ? 'Protect your account' : 'Two-step login',
      detail: setup
          ? 'Add Godview to your authenticator app, then enter the 6-digit code.'
          : 'Enter the 6-digit code from your authenticator app.',
      children: [
        if (setup) ...[
          const SizedBox(height: 22),
          if (uri == null && error.isEmpty) const Text('Getting ready…', style: TextStyle(color: C.text3)),
          if (uri == null && error.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() => error = '');
                _enroll();
              },
              child: const Text('Try setup again'),
            ),
          if (uri != null) ...[
            // Scan with the authenticator on another phone or tablet, or
            // add it straight to the one on this phone.
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: C.border),
                ),
                // The fixed box matters: the page measures its content first, which the
                // code can't answer for itself, and the whole screen failed to draw.
                child: SizedBox.square(
                  dimension: 176,
                  child: QrImageView(
                    data: uri!,
                    size: 176,
                    padding: EdgeInsets.zero,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: C.text),
                    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: C.text),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => launchUrl(Uri.parse(uri!), mode: LaunchMode.externalApplication),
              child: const Text('Open the authenticator app'),
            ),
            const SizedBox(height: 14),
            const Text(
              'Or enter this key in the app. Added Godview before? Use this new one.',
              style: TextStyle(fontSize: 13, color: C.text3),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: SelectableText(key, style: const TextStyle(fontFamily: 'Menlo', fontSize: 13, letterSpacing: 0.5)),
                ),
                IconButton(
                  tooltip: 'Copy the key',
                  onPressed: () => Clipboard.setData(ClipboardData(text: secret!)),
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ],
            ),
          ],
        ],
        const SizedBox(height: 28),
        Semantics(
          label: '6-digit authenticator code',
          child: ListenableBuilder(
            listenable: Listenable.merge([focus, code]),
            builder: (context, _) {
              final selection = code.selection;
              final caret = (selection.isValid ? selection.extentOffset : code.text.length).clamp(0, 5);
              final digits = code.text;
              return Stack(
                alignment: Alignment.center,
                children: [
                  ExcludeSemantics(
                    child: Row(
                      children: [
                        for (int i = 0; i < 6; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 130),
                              height: 62,
                              alignment: Alignment.center,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color: selection.isValid && selection.start <= i && i < selection.end
                                    ? C.border
                                    : i < digits.length || focus.hasFocus && i == caret
                                    ? Colors.white
                                    : const Color(0xFFF6F6F7),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: error.isNotEmpty
                                      ? C.danger
                                      : focus.hasFocus && i == caret
                                      ? accessInk
                                      : C.border,
                                  width: focus.hasFocus && i == caret ? 1.8 : 1,
                                ),
                              ),
                              child: i < digits.length
                                  ? Text(digits[i], style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w600))
                                  : Container(
                                      width: focus.hasFocus && i == caret ? 2 : 7,
                                      height: focus.hasFocus && i == caret ? 25 : 7,
                                      decoration: BoxDecoration(
                                        color: focus.hasFocus && i == caret ? accessInk : const Color(0xFFCFD0D5),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // A single native field keeps selection, paste and autofill intact.
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (context, box) => TextField(
                        focusNode: focus,
                        readOnly: busy,
                        enabled: !setup || factorId != null,
                        controller: code,
                        autofocus: !setup,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                        style: TextStyle(color: Colors.transparent, fontSize: 16, letterSpacing: box.maxWidth / 6 - 10),
                        showCursor: false,
                        decoration: null,
                        textAlignVertical: TextAlignVertical.center,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) => setState(() => error = ''),
                        onSubmitted: (_) => _verify(),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        if (error.isNotEmpty) ...[const SizedBox(height: 12), Text(error, style: const TextStyle(color: C.danger, fontSize: 13))],
        const SizedBox(height: 18),
        AccessButton(setup ? 'Finish setup' : 'Verify and sign in', onPressed: ready ? _verify : null, busy: busy),
        const SizedBox(height: 8),
        TextButton(onPressed: busy ? null : widget.onSignOut, child: const Text('Sign out')),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../theme.dart';
import 'common.dart';

// Owner only, on Account: the school's UPI ID, so parents can pay fees from
// their UPI app straight to the school's bank (no gateway, no fee). Empty:
// parents see "Pay at the school office". Same as SchoolUpi.jsx on the web.
final _valid = RegExp(r'^[A-Za-z0-9._-]{2,128}@[A-Za-z][A-Za-z0-9.-]{1,64}$');

class UpiSettingTile extends StatefulWidget {
  const UpiSettingTile({super.key, required this.app});
  final AppState app;

  @override
  State<UpiSettingTile> createState() => _UpiSettingTileState();
}

class _UpiSettingTileState extends State<UpiSettingTile> {
  @override
  Widget build(BuildContext context) {
    final raw = widget.app.school.raw;
    final upi = raw['upi_id'] as String?;
    return Tile(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          radius: 18,
          backgroundColor: C.brandSoft,
          child: Icon(Icons.currency_rupee_rounded, size: 19, color: C.brand),
        ),
        title: Text(upi ?? 'Set up UPI', style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(upi == null ? 'Parents pay fees from their UPI app, straight to the school’s bank. No fee.' : 'Parents pay fees here from their UPI app'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () async {
          final saved = await showModalBottomSheet<bool>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            useRootNavigator: true,
            builder: (_) => _UpiSheet(app: widget.app),
          );
          if (saved == true && mounted) setState(() {});
        },
      ),
    );
  }
}

class _UpiSheet extends StatefulWidget {
  const _UpiSheet({required this.app});
  final AppState app;

  @override
  State<_UpiSheet> createState() => _UpiSheetState();
}

class _UpiSheetState extends State<_UpiSheet> {
  late final raw = widget.app.school.raw;
  late final code = TextEditingController(text: raw['upi_mcc'] as String? ?? '');
  late final upi = TextEditingController(text: raw['upi_id'] as String? ?? '');
  late final name = TextEditingController(text: raw['upi_name'] as String? ?? widget.app.school.name);
  bool busy = false;
  String? error;

  bool get ok => upi.text.trim().isEmpty || _valid.hasMatch(upi.text.trim());

  @override
  void dispose() {
    code.dispose();
    upi.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final mcc = code.text.trim();
    if (upi.text.trim().isNotEmpty && mcc.isNotEmpty && (!RegExp(r'^[0-9]{4}$').hasMatch(mcc) || mcc == '0000')) {
      return setState(() => error = 'Use the four-digit merchant category code issued by your bank.');
    }
    if (!ok) return setState(() => error = 'That doesn’t look like a UPI ID. It looks like schoolname@okhdfcbank.');
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final row = await setSchoolUpi(widget.app.school.id, upi.text, name.text, raw.containsKey('upi_mcc') || mcc.isNotEmpty ? mcc : null);
      if (row.containsKey('upi_mcc')) raw['upi_mcc'] = row['upi_mcc'];
      raw['upi_id'] = row['upi_id'];
      raw['upi_name'] = row['upi_name'];
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save. Check your internet and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('UPI for fees', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text(
          'Use the school’s business UPI ID, from its bank or a business UPI app. Each payment then waits on Fees until someone finds its UTR in the bank and confirms it.',
          style: TextStyle(color: C.text3, fontSize: 13),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: upi,
          autocorrect: false,
          keyboardType: TextInputType.emailAddress,
          onChanged: (_) => setState(() {
            code.clear();
            error = null;
          }),
          decoration: const InputDecoration(labelText: 'School’s UPI ID', hintText: 'e.g. tejasschool@icici'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: name,
          maxLength: 60,
          decoration: const InputDecoration(labelText: 'Name on the account', counterText: ''),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: code,
          maxLength: 4,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Merchant category code (optional)', helperText: 'Only enter the MCC issued for this UPI ID.', counterText: ''),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(error!, style: const TextStyle(color: C.danger, fontSize: 13)),
          ),
        const SizedBox(height: 18),
        FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Saving…' : 'Save')),
        if ((raw['upi_id'] as String?) != null)
          TextButton(
            onPressed: busy
                ? null
                : () {
                    upi.clear();
                    _save();
                  },
            child: const Text('Turn off UPI payments', style: TextStyle(color: C.danger)),
          ),
      ],
    ),
  );
}

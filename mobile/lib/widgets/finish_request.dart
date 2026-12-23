import 'package:flutter/material.dart';

import '../data/models.dart';
import '../data/signup_api.dart';
import '../theme.dart';
import 'date_field.dart';

const _documents = {'id_proof': 'Aadhaar or PAN', 'address_proof': 'Address proof', 'education_cert': 'Education certificate'};
const _addressProofs = {'aadhaar': 'Aadhaar card', 'pan': 'PAN card', 'dl': 'Driving licence', 'passport': 'Passport', 'voter_id': 'Voter ID', 'other': 'Other'};

// How many of the three KYC documents a request still needs (an address
// proof counts once they've said what it is).
int documentsLeft(DbRow r) => [
  r['id_proof_path'] != null,
  r['address_proof_path'] != null && r['address_proof_type'] != null,
  r['education_cert_path'] != null,
].where((x) => !x).length;

// While a request to join waits: the KYC documents, saved as they're picked.
// Teachers can't be approved without them.
class RequestDocuments extends StatefulWidget {
  const RequestDocuments({super.key, required this.api, required this.userId, required this.request, required this.onChange});
  final SignupApi api;
  final String userId;
  final DbRow request;
  final ValueChanged<DbRow> onChange;

  @override
  State<RequestDocuments> createState() => _RequestDocumentsState();
}

class _RequestDocumentsState extends State<RequestDocuments> {
  final busy = <String>{};
  String error = '';

  Future<void> _add(String kind) async {
    final from = await showModalBottomSheet<DocumentSource>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      backgroundColor: C.surface,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, DocumentSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from photos'), onTap: () => Navigator.pop(c, DocumentSource.photos)),
          ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: const Text('Choose a PDF'), onTap: () => Navigator.pop(c, DocumentSource.file)),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (from == null) return;
    try {
      final doc = await widget.api.pickDocument(from);
      if (doc == null || !mounted) return;
      if (doc.bytes.length > 8 * 1024 * 1024) return setState(() => error = 'That file is over 8 MB. Pick a smaller one.');
      setState(() {
        busy.add(kind);
        error = '';
      });
      final path = await widget.api.addDocument(widget.userId, '${widget.request['id']}', kind, doc);
      if (mounted) widget.onChange({'${kind}_path': path});
    } catch (_) {
      if (mounted) setState(() => error = 'That didn’t save. Try again.');
    } finally {
      if (mounted) setState(() => busy.remove(kind));
    }
  }

  Future<void> _type(String? type) async {
    if (type == null) return;
    setState(() => error = '');
    try {
      await widget.api.update('${widget.request['id']}', {'address_proof_type': type});
      if (mounted) widget.onChange({'address_proof_type': type});
    } catch (_) {
      if (mounted) setState(() => error = 'That didn’t save. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final ink = Theme.of(context).colorScheme.primary;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 18),
      for (final d in _documents.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Material(
            color: C.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: C.border)),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              minTileHeight: 62,
              contentPadding: const EdgeInsets.fromLTRB(14, 0, 18, 0),
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: r['${d.key}_path'] == null ? C.surface2 : ink,
                child: r['${d.key}_path'] == null ? Icon(Icons.upload_rounded, size: 18, color: ink) : const Icon(Icons.check_rounded, size: 18, color: Colors.white),
              ),
              title: Text(d.value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              trailing: busy.contains(d.key)
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(r['${d.key}_path'] == null ? 'Add' : 'Change', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ink)),
              onTap: busy.contains(d.key) ? null : () => _add(d.key),
            ),
          ),
        ),
        if (d.key == 'address_proof' && r['address_proof_path'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: DropdownButtonFormField<String>(
              initialValue: r['address_proof_type'] as String?,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Which document is it?'),
              items: [for (final t in _addressProofs.entries) DropdownMenuItem(value: t.key, child: Text(t.value))],
              onChanged: _type,
            ),
          ),
      ],
      const SizedBox(height: 14),
      Text(
        '${r['needs_kyc'] == true ? '' : 'Optional. '}Only the school’s owner and admins can see them.',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: C.text3),
      ),
      if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error, textAlign: TextAlign.center, style: const TextStyle(color: C.danger))),
    ]);
  }
}

// A few details that go onto their staff record when they're approved.
class RequestDetails extends StatefulWidget {
  const RequestDetails({super.key, required this.api, required this.request, required this.onSaved});
  final SignupApi api;
  final DbRow request;
  final ValueChanged<DbRow> onSaved;

  @override
  State<RequestDetails> createState() => _RequestDetailsState();
}

class _RequestDetailsState extends State<RequestDetails> {
  late final fields = {for (final k in ['qualification', 'emergency_name', 'emergency_phone']) k: TextEditingController(text: '${widget.request[k] ?? ''}')};
  late String? dob = widget.request['dob'] as String?, joined = widget.request['joining_date'] as String?;
  bool busy = false;
  String error = '';

  @override
  void dispose() {
    for (final f in fields.values) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      busy = true;
      error = '';
    });
    final details = <String, dynamic>{'dob': dob, 'joining_date': joined, for (final f in fields.entries) f.key: f.value.text.trim()};
    try {
      await widget.api.update('${widget.request['id']}', details);
      if (mounted) widget.onSaved(details);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t save. Check your internet and try again.';
        });
      }
    }
  }

  Widget _text(String key, String label, {TextInputType? keyboard}) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(controller: fields[key], keyboardType: keyboard, textCapitalization: TextCapitalization.words, decoration: InputDecoration(labelText: label)),
  );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 14),
      DateField(label: 'Date of birth', value: dob, first: DateTime(1930), last: DateTime(now.year - 15, now.month, now.day - 1), start: DateTime(1990), onChanged: (d) => setState(() => dob = d)),
      const SizedBox(height: 14),
      DateField(label: 'Joined the school on', value: joined, first: DateTime(1950), last: DateTime(now.year + 1), onChanged: (d) => setState(() => joined = d)),
      _text('qualification', 'Qualification'),
      _text('emergency_name', 'Emergency contact'),
      _text('emergency_phone', 'Their phone', keyboard: TextInputType.phone),
      if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error, style: const TextStyle(color: C.danger))),
      const SizedBox(height: 20),
      FilledButton(onPressed: busy ? null : _save, child: Text(busy ? 'Saving…' : 'Save')),
    ]);
  }
}

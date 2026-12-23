import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/api.dart' show heroUrl;
import '../data/models.dart';
import '../data/signup_api.dart';
import '../theme.dart';
import '../widgets/swipe_back.dart';
import '../widgets/access_panel.dart';
import '../widgets/account_switcher.dart';
import '../widgets/finish_request.dart';
import '../widgets/school_welcome.dart';
import 'waiting.dart';

enum _Stage { loading, code, details, review, classes, pending, more, declined, unavailable }

class StaffSignup extends StatefulWidget {
  const StaffSignup({super.key, required this.user, required this.onRefresh, required this.onSignOut, this.api = const SignupApi()});
  final SignupApi api;
  final User user;
  final VoidCallback onRefresh, onSignOut;

  @override
  State<StaffSignup> createState() => _StaffSignupState();
}

class _StaffSignupState extends State<StaffSignup> {
  final code = TextEditingController();
  final name = TextEditingController();
  final other = TextEditingController();
  final phone = TextEditingController();
  final subjects = TextEditingController();
  String? role, poster;
  bool welcoming = false;
  bool editing = false; // back from the waiting screen
  DbRow? request; // the one waiting, which they finish here
  bool get canFinish => request?['needs_kyc'] != null;
  bool get needsDocs => request?['needs_kyc'] == true && documentsLeft(request!) > 0;
  String school = '', policy = '', error = '';
  bool busy = false, agreed = false;
  Uint8List? photo;
  _Stage stage = _Stage.loading;
  String get job => role == 'Other' ? other.text.trim() : role ?? '';
  bool get active => mounted && widget.api.isCurrent(widget.user.id);

  @override
  void initState() {
    super.initState();
    final meta = widget.user.userMetadata;
    name.text = (meta?['full_name'] ?? meta?['name'] ?? '').toString();
    _load();
  }

  @override
  void dispose() {
    for (final field in [code, name, other, phone, subjects]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await widget.api.requests();
      if (!active) return;
      final last = rows.firstOrNull;
      setState(() {
        school = last?['school_name'] ?? '';
        request = last;
        stage = switch (last?['status']) {
          'pending' => _pending(last!),
          'rejected' || 'declined' => _Stage.declined,
          _ => _Stage.code,
        };
      });
    } catch (_) {
      if (active) setState(() => stage = _Stage.unavailable);
    }
  }

  // A teacher's classes first, then documents and details: what's left.
  _Stage _pending(DbRow r) => !classesDone(r) ? _Stage.classes : r['needs_kyc'] == true && documentsLeft(r) == 0 && !detailsDone(r) ? _Stage.more : _Stage.pending;

  // The owner said no, or the request is gone.
  void _answered(List<DbRow> rows) {
    if (rows.isEmpty) return widget.onRefresh();
    request = rows.first;
    _go(request!['status'] == 'pending' ? _pending(request!) : _Stage.declined);
  }

  void _go(_Stage next) {
    FocusScope.of(context).unfocus();
    setState(() {
      error = '';
      stage = next;
    });
  }

  Future<void> _run(Future<void> Function() action, String message) async {
    if (busy || !active) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await action();
    } catch (_) {
      if (active) setState(() => error = message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _find() => _run(() async {
    if (code.text.trim().isEmpty) {
      setState(() => error = 'Enter or paste your school code.');
      return;
    }
    final schools = await widget.api.lookup(code.text.trim());
    if (!mounted || !active) return;
    if (schools.isEmpty) {
      setState(() => error = 'No school found. Check the code with your school office.');
      return;
    }
    school = schools.first['school_name'];
    policy = (schools.first['staff_policy'] as String? ?? '').trim();
    agreed = false;
    poster = heroUrl(schools.first['hero_poster_path'] as String?);
    final url = poster;
    if (url != null) {
      // Give the school's Home poster a head start before the timed greeting.
      await precacheImage(NetworkImage(url), context, onError: (_, _) {}).timeout(const Duration(milliseconds: 1200), onTimeout: () {});
      if (!active) return;
    }
    welcoming = true;
    _go(_Stage.details);
  }, 'Couldn’t check the code. Try again.');

  Future<void> _pick() => _run(() async {
    final bytes = await widget.api.pickPhoto();
    if (bytes != null && active) setState(() => photo = bytes);
  }, 'Couldn’t open that photo. Choose a JPG or PNG.');

  Future<void> _send() => _run(() async {
    if (photo == null || job.isEmpty || name.text.trim().isEmpty || (policy.isNotEmpty && !agreed)) return;
    await widget.api.submit(
      userId: widget.user.id,
      photo: photo!,
      code: code.text.trim(),
      name: name.text.trim(),
      job: job,
      phone: phone.text.trim(),
      subjects: role == 'Teacher' ? subjects.text.trim() : '',
      agreed: agreed,
    );
    if (!active) return;
    // A rotated code can return without inserting a request.
    final rows = await widget.api.requests();
    if (!active) return;
    final sent = rows.where((r) => r['school_name'] == school && r['status'] == 'pending').firstOrNull;
    if (sent != null) {
      request = sent;
      _go(_pending(sent));
    } else {
      widget.onRefresh();
    }
  }, 'Couldn’t confirm the request. Check your connection and try again.');

  Widget _field(TextEditingController controller, String label, {TextInputType? keyboard}) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: TextField(
      controller: controller,
      enabled: !busy,
      keyboardType: keyboard,
      textInputAction: TextInputAction.next,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _action(String label, VoidCallback? action) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: AccessButton(label, onPressed: action, busy: busy),
  );

  Future<void> _paste() async {
    ClipboardData? value;
    try {
      value = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      if (active) setState(() => error = 'Couldn’t paste. Enter the school code instead.');
      return;
    }
    if (!active || busy || stage != _Stage.code) return;
    final text = value?.text?.trim() ?? '';
    if (text.isEmpty) {
      setState(() => error = 'Copy your school code first.');
      return;
    }
    setState(() {
      code.text = text;
      error = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (welcoming) {
      return SchoolWelcome(
        school: school,
        name: name.text,
        poster: poster,
        onContinue: () {
          if (active) setState(() => welcoming = false);
        },
      );
    }
    final email = widget.user.email ?? '';
    if (stage == _Stage.pending && !editing && (!canFinish || requestComplete(request!))) {
      return WaitingScreen(
        api: widget.api,
        userId: widget.user.id,
        request: request!,
        name: '${request!['name'] ?? name.text}',
        onOpen: widget.onRefresh,
        onAnswer: _answered,
        onMenu: () => showAccounts(context, widget.onSignOut, onEdit: canFinish
            ? () => setState(() {
                editing = true;
                if (asksClasses(request!)) stage = _Stage.classes;
              })
            : null),
      );
    }
    final (title, detail) = switch (stage) {
      _Stage.loading => ('Staff access', 'Checking your requests…'),
      _Stage.unavailable => ('Can’t check access', 'Check your connection and try again.'),
      _Stage.code => ('Join your school', 'Use the code from your school office.'),
      _Stage.details => ('Your profile', school),
      _Stage.review => ('Review request', school),
      _Stage.classes => ('Your classes', 'Request sent. Which classes do you teach at $school?'),
      _Stage.pending when needsDocs => ('Add your documents', '$school can approve you once all three are in.'),
      _Stage.pending => ('Your documents', request?['needs_kyc'] == true ? 'All three are in.' : 'Add any you have for $school.'),
      _Stage.more => ('Your details', 'For your staff record at $school.'),
      _Stage.declined => ('Request not approved', 'Check with $school, then ask again.'),
    };
    final back = switch (stage) {
      _Stage.details => _Stage.code,
      _Stage.review => _Stage.details,
      _Stage.more => _Stage.pending,
      _Stage.pending when canFinish && asksClasses(request!) => _Stage.classes,
      _ => null,
    };
    return PopScope(
      canPop: back == null && !busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !busy && back != null) _go(back);
      },
      child: SwipeBack(on: () => back != null && !busy, onBack: () => _go(back!), child: AccessPanel(
        compact: stage == _Stage.details || stage == _Stage.review || stage == _Stage.classes || stage == _Stage.more || (stage == _Stage.pending && canFinish),
        step: switch (stage) {
          _Stage.code => 1,
          _Stage.details => 2,
          _Stage.review => 3,
          _ => null,
        },
        pass: switch (stage) {
          _Stage.declined => SchoolPass(name: school, caption: email, picture: 'paper-plane'),
          _Stage.unavailable => SchoolPass(name: 'School staff', caption: email, picture: 'telephone'),
          _Stage.loading => SchoolPass(name: 'School staff', caption: email, scanning: true, picture: 'id-card'),
          _ => null,
        },
        pic: switch (stage) {
          _Stage.code => 'join',
          _ => null,
        },
        title: title,
        detail: detail,
        children: [
          if (stage == _Stage.review || (stage == _Stage.pending && !canFinish))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(email, style: const TextStyle(fontSize: 13, color: C.text3)),
            ),
          if (stage == _Stage.code) ...[
            const SizedBox(height: 30),
            TextField(
              controller: code,
              enabled: !busy,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18, letterSpacing: 1),
              decoration: InputDecoration(
                hintText: 'School code',
                hintStyle: const TextStyle(fontSize: 17, color: C.text3, fontWeight: FontWeight.w500, letterSpacing: 0),
                contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 21),
                suffixIcon: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextButton.icon(
                    onPressed: busy ? null : _paste,
                    icon: const Icon(Icons.content_paste_rounded, size: 17),
                    label: const Text('Paste'),
                  ),
                ),
              ),
              onChanged: (_) => setState(() => error = ''),
              onSubmitted: (_) => _find(),
            ),
          ],
          if (stage == _Stage.details) ...[
            const SizedBox(height: 22),
            StaffBadge(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: busy ? null : _pick,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                    child: Column(
                      children: [
                        Container(
                          width: 34,
                          height: 5,
                          decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(4)),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Stack(
                              children: [
                                CircleAvatar(
                                  radius: 35,
                                  backgroundColor: Colors.white24,
                                  backgroundImage: photo == null ? null : MemoryImage(photo!),
                                  child: photo == null ? const Icon(Icons.person_rounded, size: 46, color: Colors.white) : null,
                                ),
                                const Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: CircleAvatar(
                                    radius: 13,
                                    backgroundColor: Colors.white,
                                    child: Icon(Icons.camera_alt_rounded, size: 15, color: C.text),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name.text.trim().isEmpty ? 'Your name' : name.text.trim(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    job.isEmpty ? 'School staff' : job,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 12),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              photo == null ? 'Add your photo' : 'Change photo',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            _field(name, 'Full name'),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: role,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Job title'),
              items: [
                for (final title in ['Teacher', 'Principal', 'Academic head', 'Accountant', 'Receptionist', 'Admin', 'Other'])
                  DropdownMenuItem(value: title, child: Text(title)),
              ],
              onChanged: busy ? null : (v) => setState(() => role = v),
            ),
            if (role == 'Other') _field(other, 'Your job title'),
            if (role == 'Teacher') _field(subjects, 'Subjects (optional)'),
            _field(phone, 'Phone (optional)', keyboard: TextInputType.phone),
          ],
          if (stage == _Stage.review) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(backgroundImage: MemoryImage(photo!)),
              title: Text(name.text.trim()),
              subtitle: Text(
                [
                  job,
                  if (role == 'Teacher' && subjects.text.trim().isNotEmpty) subjects.text.trim(),
                  if (phone.text.trim().isNotEmpty) phone.text.trim(),
                ].join(' · '),
              ),
            ),
            if (policy.isNotEmpty) ...[
              const Divider(),
              const SizedBox(height: 14),
              Text(policy, style: const TextStyle(height: 1.5)),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: agreed,
                title: const Text('I agree to the school policy'),
                onChanged: busy ? null : (v) => setState(() => agreed = v == true),
              ),
            ],
            const Text('The school owner will review your profile and decide your access.', style: TextStyle(color: C.text3, fontSize: 13)),
          ],
          if (stage == _Stage.classes)
            RequestClasses(
              api: widget.api,
              request: request!,
              onSaved: (d) {
                request = {...request!, 'no_classes': false, ...d};
                _go(editing ? _Stage.pending : _pending(request!));
              },
            ),
          if (stage == _Stage.pending && canFinish)
            RequestDocuments(
              api: widget.api,
              userId: widget.user.id,
              request: request!,
              onChange: (d) => setState(() => request = {...request!, ...d}),
            ),
          if (stage == _Stage.more)
            RequestDetails(
              api: widget.api,
              request: request!,
              onSaved: (d) {
                request = {...request!, ...d};
                editing = false;
                _go(_Stage.pending);
              },
            ),
          if (error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(error, style: const TextStyle(color: C.danger)),
              ),
            ),
          switch (stage) {
            _Stage.code => _action('Find my school', _find),
            _Stage.details => _action(
              'Review request',
              photo != null && name.text.trim().isNotEmpty && job.isNotEmpty ? () => _go(_Stage.review) : null,
            ),
            _Stage.review => _action('Send request', policy.isEmpty || agreed ? _send : null),
            _Stage.pending when needsDocs => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton(onPressed: () => _go(_Stage.more), child: const Text('Add your details')),
            ),
            _Stage.pending => _action('Next', () => _go(_Stage.more)),
            _Stage.classes || _Stage.more => const SizedBox.shrink(),
            _Stage.declined => _action('Ask again', () => _go(_Stage.code)),
            _Stage.unavailable => _action('Try again', widget.onRefresh),
            _Stage.loading => const SizedBox.shrink(),
          },
          if (stage == _Stage.code)
            Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Center(
                child: TextButton(
                  onPressed: busy ? null : widget.onSignOut,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: C.surface2,
                        child: Text(
                          email.isEmpty ? '?' : email[0].toUpperCase(),
                          style: const TextStyle(color: C.text, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              email,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: C.text),
                            ),
                            const Text(
                              'Switch account',
                              style: TextStyle(color: C.text3, fontSize: 12, fontWeight: FontWeight.w500),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Icon(Icons.swap_horiz_rounded, size: 20, color: C.text3),
                    ],
                  ),
                ),
              ),
            )
          else if (back != null)
            TextButton(onPressed: busy ? null : () => _go(back), child: const Text('Back'))
          else ...[
            const SizedBox(height: 6),
            TextButton(onPressed: busy ? null : () => showAccounts(context, widget.onSignOut), child: const Text('Switch account')),
          ],
        ],
      )),
    );
  }
}

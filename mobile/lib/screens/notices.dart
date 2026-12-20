import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';

// The noticeboard, as on the web: news, updates and circulars, pinned ones
// first. Notices Edit posts; the author (or an owner or admin) can pin or
// remove one.

// A getter, so the school's colour is read each time.
Map<String, (Color, Color)> get _tagColors => {
  'sports': (C.brand, C.brandSoft),
  'academic': (Color(0xFF7552C2), Color(0xFFF2EDFB)),
  'cultural': (Color(0xFFC23F7C), Color(0xFFFCEDF4)),
  'environment': (C.success, C.successSoft),
  'other': (C.warning, C.warningSoft),
};

String noticeWhen(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Yesterday';
  return DateFormat(days > 300 ? 'd MMM yyyy' : 'd MMM', 'en_IN').format(t);
}

int _sort(Notice a, Notice b) {
  if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
  return b.createdAt.compareTo(a.createdAt);
}

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key});

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  List<Notice>? notices;
  Map<String, String> urls = {};
  String? error;
  String? schoolId;

  Future<void> _load(AppState app) async {
    setState(() => error = null);
    try {
      await clearExpiredNoticeImages(app.school.id);
      final list = await listNotices(app.school.id);
      if (!mounted) return;
      setState(() => notices = list);
      await _links(list);
    } catch (_) {
      if (mounted) setState(() => error = 'Couldn’t load notices. Check your internet and try again.');
    }
  }

  Future<void> _links(List<Notice> list) async {
    final got = await noticeImageUrls([
      for (final n in list)
        if (n.showsImage) n.imagePath!,
    ]);
    if (mounted) setState(() => urls = {...urls, ...got});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.of(context);
    if (app.school.id != schoolId) {
      schoolId = app.school.id;
      notices = null;
      _load(app);
    }
  }

  void _put(Notice n) => setState(() => notices = [n, ...?notices?.where((x) => x.id != n.id)]..sort(_sort));

  Future<void> _compose(AppState app) async {
    final posted = await Navigator.of(context).push<Notice>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ComposeNotice(app: app)));
    if (posted == null) return;
    _put(posted);
    _links([posted]);
  }

  Future<void> _pin(Notice n) async {
    try {
      _put(await updateNotice(n.id, {'pinned': !n.pinned}));
    } catch (_) {
      _say('Couldn’t change that. Check your internet.');
    }
  }

  Future<void> _remove(Notice n) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this notice?'),
        content: Text('“${n.title}” goes for everyone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove', style: TextStyle(color: C.danger)),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await deleteNotice(n);
      setState(() => notices = notices?.where((x) => x.id != n.id).toList());
    } catch (_) {
      _say('Couldn’t remove that. Check your internet.');
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final list = notices;
    // Clear of the tab bar only when it's a tab (it also opens from Home).
    final inTabs = ModalRoute.of(context)?.isFirst ?? true;
    return Scaffold(
      appBar: AppBar(title: const Text('Notices')),
      floatingActionButton: app.postsNotices
          ? Padding(
              padding: EdgeInsets.only(bottom: inTabs ? 78 : 0),
              child: FloatingActionButton.extended(
                onPressed: () => _compose(app),
                backgroundColor: C.brand,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Post', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            )
          : null,
      body: error != null && list == null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorNote(error!, onRetry: () => _load(app)),
            )
          : list == null
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
          : RefreshIndicator(
              onRefresh: () => _load(app),
              child: list.isEmpty
                  ? ListView(
                      children: [
                        EmptyNote(app.postsNotices ? 'No notices yet. Post news, updates and circulars for the school here.' : 'No notices yet. News and circulars from the school show up here.'),
                      ],
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, inTabs ? 160 : 90),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final n = list[i];
                        final manage = app.postsNotices && (app.isAdmin || n.createdBy.toLowerCase() == app.email);
                        return NoticeCard(
                          notice: n,
                          image: urls[n.imagePath],
                          staffView: app.postsNotices,
                          onPin: manage ? () => _pin(n) : null,
                          onRemove: manage ? () => _remove(n) : null,
                          onLetter: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LetterScreen(school: app.school.raw, notice: n),
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.notice, this.image, this.staffView = false, this.onPin, this.onRemove, this.onLetter});
  final Notice notice;
  final String? image;
  final bool staffView;
  final VoidCallback? onPin, onRemove, onLetter;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    final tag = _tagColors[n.category];
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radiusTile),
        side: BorderSide(color: n.pinned ? C.brand.withValues(alpha: 0.35) : C.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: n.letterhead ? onLetter : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (n.showsImage)
              GestureDetector(
                onTap: image == null ? null : () => Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _Picture(image!, n.imagePath!))),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: image == null
                      ? Container(color: C.surface2)
                      : CachedNetworkImage(
                          imageUrl: image!,
                          cacheKey: n.imagePath,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => Container(color: C.surface2),
                        ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 8, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (n.eventOn != null) ...[DateLeaf(n.eventOn!), const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2, right: 8),
                          child: Text(n.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.3)),
                        ),
                        if (tag != null || n.letterhead) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: [
                              if (n.letterhead) Pill('Letter', color: C.brand, soft: C.brandSoft),
                              if (tag != null) Pill(noticeCategories[n.category] ?? '', color: tag.$1, soft: tag.$2),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onPin != null || onRemove != null)
                    PopupMenuButton<String>(
                      tooltip: 'More',
                      icon: Icon(n.pinned ? Icons.push_pin_rounded : Icons.more_horiz_rounded, color: n.pinned ? C.brand : C.text3, size: 20),
                      onSelected: (v) => v == 'pin' ? onPin?.call() : onRemove?.call(),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'pin', child: Text(n.pinned ? 'Unpin' : 'Pin to top')),
                        const PopupMenuItem(
                          value: 'remove',
                          child: Text('Remove', style: TextStyle(color: C.danger)),
                        ),
                      ],
                    )
                  else if (n.pinned)
                    Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.push_pin_rounded, color: C.brand, size: 18, semanticLabel: 'Pinned'),
                    ),
                ],
              ),
            ),
            if (n.body.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                child: n.letterhead
                    ? Text(
                        n.body.trim().replaceAll(RegExp(r'\s+'), ' '),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: C.text2, height: 1.45),
                      )
                    : _Body(n.body.trim()),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Text([if (n.authorName != null) n.authorName!, noticeWhen(n.createdAt)].join(' · '), style: const TextStyle(fontSize: 13, color: C.text3)),
                  ),
                  if (staffView && !n.forParents)
                    const Row(
                      children: [
                        Icon(Icons.badge_outlined, size: 15, color: C.text3),
                        SizedBox(width: 4),
                        Text(
                          'Staff only',
                          style: TextStyle(fontSize: 12, color: C.text3, fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                  if (n.letterhead)
                    Text(
                      'Read letter',
                      style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Long text cut to four lines, with Read more only when it really is cut.
class _Body extends StatefulWidget {
  const _Body(this.text);
  final String text;

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(color: C.text2, height: 1.45, fontSize: 14.5);
    return LayoutBuilder(
      builder: (context, box) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 4,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final cut = tp.didExceedMaxLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.text, style: style, maxLines: open ? null : 4, overflow: open ? null : TextOverflow.ellipsis),
            if (cut || open)
              GestureDetector(
                onTap: () => setState(() => open = !open),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    open ? 'Show less' : 'Read more',
                    style: TextStyle(color: C.brand, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// A notice's date as a little tear-off calendar leaf.
class DateLeaf extends StatelessWidget {
  const DateLeaf(this.iso, {super.key});
  final String iso;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(iso);
    if (d == null) return const SizedBox();
    return Semantics(
      label: DateFormat('EEEE, d MMMM', 'en_IN').format(d),
      excludeSemantics: true,
      child: Container(
        width: 48,
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: C.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: C.danger,
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                DateFormat('MMM', 'en_IN').format(d).toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.6),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('${d.day}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.1)),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                DateFormat('EEE', 'en_IN').format(d),
                style: const TextStyle(fontSize: 10, color: C.text3, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture(this.url, this.path);
  final String url, path;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    body: Center(
      child: InteractiveViewer(
        child: CachedNetworkImage(imageUrl: url, cacheKey: path),
      ),
    ),
  );
}

// ---------------------------------------------------------------- letter ---

// The notice as the school's letter: logo and name, title, date, greeting,
// the text and the sign-off. preview: while posting, with a Post button.
class LetterScreen extends StatefulWidget {
  const LetterScreen({super.key, required this.school, required this.notice, this.onPost});
  final DbRow school; // the schools row: name, address, logo
  final Notice notice;
  final Future<void> Function()? onPost;

  @override
  State<LetterScreen> createState() => _LetterScreenState();
}

class _LetterScreenState extends State<LetterScreen> {
  bool busy = false;
  String? error;

  Future<void> _post() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onPost!();
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Couldn’t post. Check your internet and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.notice;
    final school = widget.school;
    final address = [school['address'], school['city'], school['state'], school['pincode']].where((x) => x != null && '$x'.trim().isNotEmpty).join(', ');
    final logo = logoUrl(school['logo_path'] as String?);
    final date = DateTime.tryParse(n.createdAt)?.toLocal() ?? DateTime.now();
    return Scaffold(
      appBar: AppBar(title: Text(widget.onPost == null ? 'Letter' : 'Check the letter')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 30),
            decoration: BoxDecoration(
              color: C.surface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: C.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (logo != null) Center(child: Image.network(logo, height: 56, errorBuilder: (_, _, _) => const SizedBox())),
                const SizedBox(height: 8),
                Text(
                  '${school['name'] ?? ''}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                if (address.isNotEmpty)
                  Text(
                    address,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: C.text3),
                  ),
                const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(thickness: 1.2)),
                Text(
                  n.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, decoration: TextDecoration.underline),
                ),
                const SizedBox(height: 14),
                Text('Date: ${DateFormat('d MMMM yyyy', 'en_IN').format(date)}', textAlign: TextAlign.right, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 14),
                Text(n.forParents ? 'Dear Parents,' : 'Dear Staff,'),
                const SizedBox(height: 10),
                LetterBody(n.body),
                const SizedBox(height: 22),
                const Text('Regards,'),
                Text(n.signedBy ?? 'Principal', style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          if (error != null) ...[const SizedBox(height: 12), ErrorNote(error!)],
        ],
      ),
      bottomNavigationBar: widget.onPost == null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: FilledButton.icon(onPressed: busy ? null : _post, icon: const Icon(Icons.send_rounded, size: 18), label: Text(busy ? 'Posting…' : 'Post')),
            ),
    );
  }
}

// A letter's text from plain typing: a line starting with - is a point; a
// line ending in : with points under it is a heading.
class LetterBody extends StatelessWidget {
  const LetterBody(this.text, {super.key});
  final String text;

  static final _point = RegExp(r'^\s*[-•*]\s+');

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n').map((l) => l.trimRight()).toList();
    String? nextFilled(int i) => lines.skip(i + 1).where((l) => l.trim().isNotEmpty).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < lines.length; i++)
          if (lines[i].trim().isEmpty)
            const SizedBox(height: 10)
          else if (_point.hasMatch(lines[i]))
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(lines[i].replaceFirst(_point, ''), style: const TextStyle(height: 1.45))),
                ],
              ),
            )
          else if (lines[i].trim().endsWith(':') && _point.hasMatch(nextFilled(i) ?? ''))
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Text(lines[i].trim(), style: const TextStyle(fontWeight: FontWeight.w700)),
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(lines[i], style: const TextStyle(height: 1.45)),
            ),
      ],
    );
  }
}

// --------------------------------------------------------------- compose ---

// Title, message, who sees it; a date, a picture or the letterhead if
// wanted. Short, so one screen.
class ComposeNotice extends StatefulWidget {
  const ComposeNotice({super.key, required this.app});
  final AppState app;

  @override
  State<ComposeNotice> createState() => _ComposeNoticeState();
}

class _ComposeNoticeState extends State<ComposeNotice> {
  final title = TextEditingController();
  final body = TextEditingController();
  final signedBy = TextEditingController(text: 'Principal');
  bool forParents = true;
  bool letterhead = false;
  String? eventOn;
  String? category;
  XFile? picture;
  Uint8List? pictureBytes;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    signedBy.dispose();
    super.dispose();
  }

  bool get _ready => title.text.trim().isNotEmpty && (!letterhead || body.text.trim().isNotEmpty);

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(eventOn ?? '') ?? now, firstDate: DateTime(now.year - 1), lastDate: DateTime(now.year + 2));
    if (d != null) setState(() => eventOn = DateFormat('yyyy-MM-dd').format(d));
  }

  Future<void> _pickPicture() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      setState(() {
        picture = x;
        pictureBytes = bytes;
      });
    } catch (_) {
      setState(() => error = 'Couldn’t open that picture. Try a different one.');
    }
  }

  Notice _draft() => Notice({
    'title': title.text.trim(),
    'body': body.text.trim(),
    'for_parents': forParents,
    'letterhead': letterhead,
    'signed_by': letterhead ? (signedBy.text.trim().isEmpty ? 'Principal' : signedBy.text.trim()) : null,
    'event_on': eventOn,
    'category': letterhead ? null : category,
    'created_at': DateTime.now().toIso8601String(),
  });

  // Uploads the picture and posts.
  Future<Notice> _send() async {
    final app = widget.app;
    String? path;
    try {
      if (picture != null) path = await uploadNoticeImage(app.school.id, pictureBytes!, picture!.name);
      final d = _draft().raw..remove('created_at');
      final saved = await postNotice(app.school.id, {...d, 'image_path': path});
      HapticFeedback.mediumImpact();
      return saved;
    } catch (_) {
      await removeNoticeImage(path); // don't leave an unused picture behind
      rethrow;
    }
  }

  Future<void> _post() async {
    if (!_ready) return;
    if (letterhead) {
      // Check it as a letter before it goes out.
      Notice? saved;
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => LetterScreen(school: widget.app.school.raw, notice: _draft(), onPost: () async => saved = await _send()),
        ),
      );
      if (ok == true && mounted) Navigator.of(context).pop(saved);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final saved = await _send();
      if (mounted) Navigator.of(context).pop(saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = picture != null ? 'Couldn’t post. Check your internet, or try a different picture.' : 'Couldn’t post. Check your internet and try again.';
        });
      }
    }
  }

  Widget _chip(IconData icon, String label, VoidCallback onTap, {bool on = false, VoidCallback? onClear}) => Padding(
    padding: const EdgeInsets.only(right: 8, bottom: 8),
    child: InputChip(
      avatar: Icon(icon, size: 17, color: on ? C.brand : C.text2),
      label: Text(label),
      selected: on,
      showCheckmark: false,
      onPressed: onTap,
      onDeleted: onClear,
      deleteIcon: const Icon(Icons.close_rounded, size: 16),
      selectedColor: C.brandSoft,
      side: BorderSide(color: on ? C.brand : C.border),
      labelStyle: TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w500, fontSize: 13, color: on ? C.brand : C.text2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return Scaffold(
      appBar: AppBar(title: const Text('New notice')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          TextField(
            controller: title,
            autofocus: true,
            maxLength: 140,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            decoration: const InputDecoration(hintText: 'Title, e.g. Sports day on Friday', counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: body,
            minLines: 4,
            maxLines: 12,
            maxLength: 4000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: letterhead ? 'Write the notice' : 'Details (optional)',
              counterText: '',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(radiusField)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(radiusField),
                borderSide: const BorderSide(color: C.border),
              ),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (letterhead)
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text('Start a line with - for a point. End the line above points with : to make it a heading.', style: TextStyle(fontSize: 12, color: C.text3)),
            ),
          if (pictureBytes != null) ...[
            const SizedBox(height: 12),
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(radiusField),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: Image.memory(pictureBytes!, fit: BoxFit.cover),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: IconButton.filledTonal(
                    tooltip: 'Remove picture',
                    onPressed: () => setState(() {
                      picture = null;
                      pictureBytes = null;
                    }),
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ),
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
                    child: const Text('Shown for $noticeImageDays days', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            children: [
              _chip(
                Icons.event_outlined,
                eventOn == null ? 'Add a date' : DateFormat('EEE, d MMM', 'en_IN').format(DateTime.parse(eventOn!)),
                _pickDate,
                on: eventOn != null,
                onClear: eventOn == null ? null : () => setState(() => eventOn = null),
              ),
              if (pictureBytes == null && !letterhead) _chip(Icons.image_outlined, 'Add a picture', _pickPicture),
              if (app.isAdmin)
                _chip(
                  Icons.workspace_premium_outlined,
                  'School letterhead',
                  () => setState(() {
                    letterhead = !letterhead;
                    category = null;
                    picture = null;
                    pictureBytes = null;
                  }),
                  on: letterhead,
                ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, icon: Icon(Icons.groups_outlined, size: 18), label: Text('Parents & staff')),
              ButtonSegment(value: false, icon: Icon(Icons.badge_outlined, size: 18), label: Text('Staff only')),
            ],
            selected: {forParents},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => forParents = v.first),
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: C.brandSoft,
              selectedForegroundColor: C.brand,
              side: const BorderSide(color: C.border),
              textStyle: const TextStyle(fontFamily: 'Montserrat', fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          if (letterhead) ...[
            const SizedBox(height: 14),
            TextField(
              controller: signedBy,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Signed by', counterText: ''),
            ),
          ] else ...[
            const SizedBox(height: 18),
            const Text('A win to celebrate? It shows on the homepage with a picture.', style: TextStyle(fontSize: 13, color: C.text3)),
            const SizedBox(height: 8),
            Wrap(
              children: [for (final e in noticeCategories.entries) PickChip(label: e.value, on: category == e.key, onTap: () => setState(() => category = category == e.key ? null : e.key))],
            ),
          ],
          if (error != null) ...[const SizedBox(height: 14), ErrorNote(error!)],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          onPressed: busy || !_ready ? null : _post,
          icon: Icon(letterhead ? Icons.visibility_outlined : Icons.send_rounded, size: 18),
          label: Text(letterhead ? 'Preview' : (busy ? 'Posting…' : 'Post')),
        ),
      ),
    );
  }
}

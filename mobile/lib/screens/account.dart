import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../push.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

// Who's signed in, which school is open (switch when in more than one), the
// school's colour (owners pick it), and sign out.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
        children: [
          Tile(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: C.brandSoft,
                  child: Text(
                    initials(app.displayName),
                    style: TextStyle(color: C.brand, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(app.displayName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                      const SizedBox(height: 2),
                      Text(app.user.email ?? '', style: const TextStyle(color: C.text3, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SectionLabel(app.memberships.length > 1 ? 'Schools' : 'School'),
          Tile(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final m in app.memberships)
                  ListTile(
                    title: Text(m.school.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(roleLabel[m.role] ?? m.role),
                    trailing: m.school.id == app.school.id ? Icon(Icons.check_rounded, color: C.brand) : null,
                    onTap: m.school.id == app.school.id ? null : () => app.switchSchool(m),
                  ),
              ],
            ),
          ),
          if (app.role == 'owner') ...[const SectionLabel('App colour'), const Tile(child: _AccentPicker())],
          const SizedBox(height: 24),
          OutlinedButton(onPressed: signOut, child: const Text('Sign out')),
        ],
      ),
    );
  }
}

// The school's colour, for everyone at the school: tap one to see it at once.
class _AccentPicker extends StatefulWidget {
  const _AccentPicker();

  @override
  State<_AccentPicker> createState() => _AccentPickerState();
}

class _AccentPickerState extends State<_AccentPicker> {
  bool saving = false;

  Future<void> _pick(AppState app, Accent a) async {
    final was = accent.value;
    if (a == was || saving) return;
    useAccent(a.key);
    setState(() => saving = true);
    try {
      await setThemeColor(app.school.id, a.key);
      app.school.raw['theme_color'] = a.key;
    } catch (_) {
      useAccent(was.key);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t save the colour. Check your internet and try again.')));
    }
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Buttons, the tab bar and the main cards take this colour, for everyone at your school.', style: TextStyle(color: C.text3, fontSize: 13)),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 0,
            runSpacing: 14,
            children: [
              for (final a in accents)
                SizedBox(
                  width: box.maxWidth / 4,
                  child: Semantics(
                    button: true,
                    selected: a == accent.value,
                    label: '${a.name} colour',
                    child: GestureDetector(
                      onTap: () => _pick(app, a),
                      child: Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            width: 48,
                            height: 48,
                            padding: EdgeInsets.all(a == accent.value ? 3 : 0),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: a == accent.value ? a.main : Colors.transparent, width: 2),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a.light, a.main, a.deep]),
                                boxShadow: [BoxShadow(color: a.main.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4), spreadRadius: -3)],
                              ),
                              child: a == accent.value ? const Center(child: Icon(Icons.check_rounded, color: Colors.white, size: 20)) : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            a.name,
                            style: TextStyle(fontSize: 12, fontWeight: a == accent.value ? FontWeight.w700 : FontWeight.w500, color: a == accent.value ? C.text : C.text2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

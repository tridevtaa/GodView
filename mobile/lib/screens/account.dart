import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

// Who's signed in, which school is open (switch when in more than one),
// and sign out.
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
            child: Row(children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: C.brandSoft,
                child: Text(initials(app.displayName), style: const TextStyle(color: C.brand, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(app.displayName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(app.user.email ?? '', style: const TextStyle(color: C.text3, fontSize: 13)),
                ]),
              ),
            ]),
          ),
          SectionLabel(app.memberships.length > 1 ? 'Schools' : 'School'),
          Tile(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (final m in app.memberships)
                ListTile(
                  title: Text(m.school.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(roleLabel[m.role] ?? m.role),
                  trailing: m.school.id == app.school.id ? const Icon(Icons.check_rounded, color: C.brand) : null,
                  onTap: m.school.id == app.school.id ? null : () => app.switchSchool(m),
                ),
            ]),
          ),
          const SizedBox(height: 24),
          OutlinedButton(onPressed: () => db.auth.signOut(), child: const Text('Sign out')),
        ],
      ),
    );
  }
}

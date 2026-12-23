import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../push.dart';
import '../data/format.dart';
import '../theme.dart';
import '../widgets/accent_picker.dart';
import '../widgets/account_switcher.dart';
import '../widgets/common.dart';
import '../widgets/upi_setting.dart';
import 'my_profile.dart';

// Who's signed in, which school is open (switch when in more than one), the
// school's colour and UPI ID for fees (owners set them), and sign out.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Tile(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MyProfileScreen(app: app))),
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
                      const SizedBox(height: 4),
                      Text('My profile', style: TextStyle(color: C.brand, fontSize: 13, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: C.text3),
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
          const SectionLabel('Switch account'),
          const Tile(padding: EdgeInsets.symmetric(vertical: 4), child: AccountRows()),
          if (app.role == 'owner') ...[
            const SectionLabel('UPI for fees'),
            UpiSettingTile(key: ValueKey('upi-${app.school.id}'), app: app),
          ],
          const SectionLabel('App colour'),
          Tile(
            child: AccentPicker(
              saveForSchool: app.role != 'owner'
                  ? null
                  : (k) async {
                      await setThemeColor(app.school.id, k);
                      app.school.raw['theme_color'] = k;
                    },
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton(onPressed: signOut, child: const Text('Sign out')),
        ],
      ),
    );
  }
}

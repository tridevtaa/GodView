import 'package:flutter/material.dart';

import '../theme.dart';

// The same etched finish on the staff ID, family pass and dashboard totals.
class Engraving extends CustomPainter {
  const Engraving();
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .85
      ..color = const Color(0x24FFFFFF);
    final step = (size.width / 48).clamp(4.5, 8.0);
    for (var i = 0; i < 20; i++) {
      canvas.drawCircle(Offset(size.width + i * .65, size.height * .99), size.width * .12 + i * step, ink);
    }
  }

  @override
  bool shouldRepaint(Engraving oldDelegate) => false;
}

class StaffBadge extends StatelessWidget {
  const StaffBadge({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF424347), Color(0xFF181B24), Color(0xFF020617)],
      ),
      borderRadius: BorderRadius.circular(23),
      boxShadow: const [BoxShadow(color: Color(0x38020617), offset: Offset(0, 13), blurRadius: 23, spreadRadius: -9)],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(23),
      child: CustomPaint(painter: const Engraving(), child: child),
    ),
  );
}

String maskedPhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  final tail = digits.length > 6 ? digits.substring(digits.length - 4) : '';
  return '+91  ••••• •${tail.padLeft(4, '•')}';
}

// Receives only the public face of the card. Never pass passwords or login codes.
class SchoolPass extends StatelessWidget {
  const SchoolPass({
    super.key,
    required this.name,
    required this.caption,
    this.face,
    this.picture,
    this.action,
    this.onTap,
    this.scanning = false,
  });
  final String name, caption;
  final Widget? face;
  final String? picture, action;
  final VoidCallback? onTap;
  final bool scanning;

  @override
  Widget build(BuildContext context) {
    final small = MediaQuery.sizeOf(context).width < 360;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final art = picture;
    return StaffBadge(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(small ? 14 : 20, 14, small ? 14 : 20, 18),
            child: Column(
              children: [
                Container(
                  width: 34,
                  height: 5,
                  decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (face != null) ...[face!, const SizedBox(width: 14)],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 20,
                              height: 1.18,
                              letterSpacing: -.45,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            caption,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFDADBE0), fontSize: 13, height: 1.4, fontWeight: FontWeight.w500),
                          ),
                          if (action != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              action!,
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (art != null) ...[
                      const SizedBox(width: 10),
                      Image.asset(
                        'assets/icons/$art.webp',
                        width: small ? 54 : 70,
                        height: small ? 54 : 70,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.medium,
                        excludeFromSemantics: true,
                      ),
                    ],
                  ],
                ),
                if (scanning) ...[
                  const SizedBox(height: 18),
                  if (reduced)
                    const Divider(height: 3, thickness: 3, color: Colors.white38)
                  else
                    const LinearProgressIndicator(
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                      minHeight: 3,
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                      semanticsLabel: 'Checking access',
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ProfilePass extends StatelessWidget {
  const ProfilePass({super.key, required this.name, required this.caption, this.url, this.onPhoto, this.busy = false});
  final String name, caption;
  final String? url;
  final bool busy;
  final VoidCallback? onPhoto;

  @override
  Widget build(BuildContext context) => SchoolPass(
    name: name,
    caption: caption,
    action: busy
        ? 'Saving photo…'
        : onPhoto == null
        ? null
        : url == null
        ? 'Add photo'
        : 'Change photo',
    onTap: busy ? null : onPhoto,
    face: Stack(
      children: [
        CircleAvatar(
          radius: 34,
          backgroundColor: Colors.white24,
          foregroundImage: url == null ? null : NetworkImage(url!),
          onForegroundImageError: url == null ? null : (_, _) {},
          child: const Icon(Icons.person_rounded, color: Colors.white, size: 42),
        ),
        if (onPhoto != null)
          const Positioned(
            right: 0,
            bottom: 0,
            child: CircleAvatar(
              radius: 13,
              backgroundColor: Colors.white,
              child: Icon(Icons.camera_alt_rounded, size: 15, color: C.text),
            ),
          ),
      ],
    ),
  );
}

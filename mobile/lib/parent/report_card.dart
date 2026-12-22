import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../data/models.dart';
import '../screens/results.dart';
import '../theme.dart';
import 'parent_api.dart';

class ParentReportCard extends StatefulWidget {
  const ParentReportCard({super.key, required this.child, required this.exam, required this.grade, required this.rows, required this.isNew});
  final Child child;
  final String exam, grade;
  final List<DbRow> rows;
  final bool Function(DbRow) isNew;
  @override
  State<ParentReportCard> createState() => _ParentReportCardState();
}

class _ParentReportCardState extends State<ParentReportCard> {
  final paper = GlobalKey();
  bool busy = false;
  Future<void> share() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary = paper.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: (4096 / boundary.size.longestSide).clamp(1, 3).toDouble());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (!mounted || data == null) return;
      await SharePlus.instance.share(
        ShareParams(
          subject: '${widget.child.name} · ${widget.exam}',
          files: [XFile.fromData(data.buffer.asUint8List(), mimeType: 'image/png')],
          fileNameOverrides: ['report-card.png'],
          sharePositionOrigin: boundary.localToGlobal(Offset.zero) & boundary.size,
        ),
      );
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t share this report card. Please try again.')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          key: paper,
          child: ColoredBox(
            color: C.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${child.school['name'] ?? 'Report card'}',
                        style: TextStyle(color: C.brand, fontWeight: FontWeight.bold),
                      ),
                      Text(child.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                      Text([widget.grade, child.sessionName, widget.exam].whereType<String>().where((v) => v.isNotEmpty).join(' · ')),
                    ],
                  ),
                ),
                ExamCard(rows: widget.rows, isNew: busy ? null : widget.isNew),
              ],
            ),
          ),
        ),
        TextButton.icon(onPressed: busy ? null : share, icon: const Icon(Icons.ios_share_rounded), label: const Text('Save or share report card')),
      ],
    );
  }
}

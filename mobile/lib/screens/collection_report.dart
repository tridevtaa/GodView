import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../data/api.dart';
import '../data/app_state.dart';
import '../data/format.dart';
import '../data/models.dart';
import '../widgets/common.dart';

String csvCell(Object? value) {
  final text = '${value ?? ''}';
  final prefix = value is String && RegExp(r'^\s*[=+@-]').hasMatch(text) ? "'" : '';
  return '"$prefix${text.replaceAll('"', '""')}"';
}

Future<void> shareReport(BuildContext context, String name, List<List<Object?>> rows) async {
  final csv = rows.map((r) => r.map(csvCell).join(',')).join('\r\n');
  final box = context.findRenderObject() as RenderBox?;
  try {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(utf8.encode('\uFEFF$csv'), mimeType: 'text/csv')],
        fileNameOverrides: ['$name.csv'],
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t share the report.')));
  }
}

(DateTime, DateTime) reportRange(DateTime now, String period, String? start) {
  final end = DateTime(now.year, now.month, now.day);
  final from = switch (period) {
    '7 days' => DateTime(now.year, now.month, now.day - 6),
    'Month' => DateTime(now.year, now.month),
    'Session' => DateTime.tryParse(start ?? '') ?? end,
    _ => end,
  };
  return (from, end);
}

Map<String, num> groupAmounts(List<DbRow> rows, String Function(DbRow) key) {
  final sums = <String, num>{};
  for (final r in rows) {
    final k = key(r);
    sums[k] = (sums[k] ?? 0) + num.parse('${r['amount']}');
  }
  return sums;
}

String ageingBucket(String? due, DateTime now) {
  final d = DateTime.tryParse(due ?? '');
  if (d == null) return 'No date';
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  return days <= 0
      ? 'Due today'
      : days <= 15
      ? '1–15 days'
      : days <= 30
      ? '16–30 days'
      : days <= 60
      ? '31–60 days'
      : '61+ days';
}

class CollectionReport extends StatefulWidget {
  const CollectionReport({super.key, required this.app});
  final AppState app;
  @override
  State<CollectionReport> createState() => _CollectionReportState();
}

class _CollectionReportState extends State<CollectionReport> {
  String period = '7 days';
  List<DbRow>? rows;
  bool failed = false;
  int request = 0;
  late DateTime from, end, previous;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final token = ++request;
    final app = widget.app;
    final range = reportRange(DateTime.now(), period, app.session?.startsOn);
    from = range.$1;
    end = range.$2;
    final length = DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;
    previous = DateTime(from.year, from.month, from.day - length);
    setState(() {
      rows = null;
      failed = false;
    });
    try {
      final result = await feeCollection(app.school.id, localDay(previous), localDay(end));
      if (mounted && token == request) setState(() => rows = result);
    } catch (_) {
      if (mounted && token == request) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final cutoff = localDay(from);
    final current = (rows ?? <DbRow>[]).where((p) => '${p['paid_on']}'.compareTo(cutoff) >= 0).toList();
    final prior = (rows ?? <DbRow>[]).where((p) => '${p['paid_on']}'.compareTo(cutoff) < 0).toList();
    num total(List<DbRow> l) => l.fold<num>(0, (t, p) => t + num.parse('${p['amount']}'));
    String method(DbRow p) => methodLabel[p['method']] ?? '${p['method']}';
    String collector(DbRow p) => '${p['collected_by'] ?? p['received_by'] ?? 'Unspecified'}';
    final balances = <String, num>{};
    final classes = <String, (num, num)>{};
    for (final s in app.students ?? const <Student>[]) {
      final f = s.fees;
      if (f == null || s.status == 'left') continue;
      final key = app.classText(s.klass, s.section);
      final old = classes[key] ?? (0, 0);
      classes[key] = (old.$1 + f.paid, old.$2 + f.billed);
      if (f.dueNow > 0) {
        final bucket = ageingBucket(f.nextDue, end);
        balances[bucket] = (balances[bucket] ?? 0) + f.dueNow;
      }
    }
    Widget breakdown(String title, Map<String, num> values) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(title),
        Tile(
          child: Column(
            children: [
              for (final e in values.entries)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.key),
                  trailing: Text(rupees(e.value), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              if (values.isEmpty) const Text('No entries'),
            ],
          ),
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fee report'),
        actions: [
          IconButton(
            tooltip: 'Share collections CSV',
            onPressed: current.isEmpty
                ? null
                : () => shareReport(context, 'collections-${localDay(from)}-${localDay(end)}', [
                    ['Date', 'Receipt', 'Student', 'Method', 'Collector', 'Amount'],
                    for (final p in current) [p['paid_on'], p['receipt_no'], p['student']?['name'], method(p), collector(p), p['amount']],
                  ]),
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final v in ['Today', '7 days', 'Month', if (app.session?.startsOn != null && app.session!.startsOn!.compareTo(localDay(end)) <= 0) 'Session'])
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(v),
                  selected: v == period,
                  onSelected: (_) {
                    period = v;
                    load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (failed)
            ErrorNote('Couldn’t load payments.', onRetry: load)
          else if (rows == null)
            const LinearProgressIndicator()
          else ...[
            Tile(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${longDate(localDay(from))} – ${longDate(localDay(end))}'),
                  Text(rupees(total(current)), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                  Text('${plural(current.length, 'payment')} · Previous ${plural(from.difference(previous).inDays, 'day')} ${rupees(total(prior))}'),
                ],
              ),
            ),
            breakdown('Payment methods', groupAmounts(current, method)),
            breakdown('Collected by', groupAmounts(current, collector)),
          ],
          breakdown('Due now by oldest due date', balances),
          const SectionLabel('Class progress · current session'),
          for (final e in classes.entries)
            if (e.value.$2 > 0)
              ListTile(
                title: Text(e.key),
                subtitle: LinearProgressIndicator(value: (e.value.$1 / e.value.$2).clamp(0.0, 1.0)),
                trailing: Text('${(100 * e.value.$1 / e.value.$2).round()}%'),
              ),
        ],
      ),
    );
  }
}

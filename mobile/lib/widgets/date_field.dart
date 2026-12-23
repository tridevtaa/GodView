import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/format.dart';

// A date in a form: looks like the text fields around it, opens the calendar.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.first, required this.last, required this.onChanged, this.start});
  final String label;
  final String? value; // yyyy-MM-dd
  final DateTime first, last;
  final DateTime? start; // where the calendar opens when empty
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(value ?? '');
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () async {
        final now = DateTime.now();
        var open = date ?? start ?? now;
        if (open.isBefore(first)) open = first;
        if (open.isAfter(last)) open = last;
        final got = await showDatePicker(context: context, initialDate: open, firstDate: first, lastDate: last);
        if (got != null) onChanged(localDay(got));
      },
      child: InputDecorator(
        isEmpty: date == null,
        decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18)),
        child: date == null ? null : Text(DateFormat('d MMM yyyy').format(date), style: const TextStyle(fontSize: 16)),
      ),
    );
  }
}

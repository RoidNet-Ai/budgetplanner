import 'package:material_ui/material_ui.dart';

import '../core/strings.dart';

Widget field(
  TextEditingController c,
  String label,
  VoidCallback onChange, {
  String? hint,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextField(
    controller: c,
    onChanged: (_) => onChange(),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      border: const OutlineInputBorder(),
    ),
  ),
);

Widget resultRow(ThemeData theme, String k, String v) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Expanded(child: Text(k, style: theme.textTheme.bodyLarge)),
      const SizedBox(width: 8),
      Text(v, style: theme.textTheme.titleLarge),
    ],
  ),
);

/// Keeps a number in reading order inside right-to-left text.
String ltr(S s, String v) => s.rtl ? '\u2066$v\u2069' : v;

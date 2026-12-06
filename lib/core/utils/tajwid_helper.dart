import 'package:flutter/material.dart';

class TajwidHelper {
  // Pemetaan tag resmi tajwid standar mushaf ke warna bacaan yang jelas
  static Color _colorForRule(String rule, Color defaultColor) {
    switch (rule) {
      case 'ghunnah':
      case 'idgham_ghunnah':
        return const Color(0xFFD81B60); // Merah Muda Tua (Dengung 2 harakat)
      case 'ikhfa':
      case 'ikhfa_shafawi':
        return const Color(0xFF2E7D32); // Hijau Zamrud (Samar)
      case 'iqlab':
        return const Color(0xFF0288D1); // Biru Langit (Membalik ke Mim)
      case 'qalqalah':
        return const Color(0xFFE65100); // Oranye Tembaga (Pantulan)
      case 'madda_normal':
      case 'madda_permissible':
        return const Color(0xFF6A1B9A); // Ungu (Mad Thabi'i / Jaiz)
      case 'madda_obligatory':
      case 'madda_necessary':
        return const Color(0xFFC62828); // Merah Tua (Mad Wajib / Lazim 4-6 harakat)
      case 'idgham_wo_ghunnah':
      case 'ham_wasl':
      case 'laam_shamsiyah':
      case 'silent':
        return Colors.grey; // Abu-abu (Tidak dibaca / lebur tanpa dengung)
      default:
        return defaultColor;
    }
  }

  static List<TextSpan> buildTajwidSpans(String taggedOrPlainText, TextStyle baseStyle, bool enabled) {
    final defaultColor = baseStyle.color ?? Colors.black;
    if (!enabled || !taggedOrPlainText.contains('<tajweed')) {
      final clean = taggedOrPlainText.replaceAll(RegExp(r'<[^>]*>'), '');
      return [TextSpan(text: clean, style: baseStyle)];
    }

    final spans = <TextSpan>[];
    final tagRegex = RegExp(r'<tajweed class=([a-z_]+)>(.*?)</tajweed>');
    int lastIndex = 0;

    for (final match in tagRegex.allMatches(taggedOrPlainText)) {
      if (match.start > lastIndex) {
        final plainPart = taggedOrPlainText
            .substring(lastIndex, match.start)
            .replaceAll(RegExp(r'<[^>]*>'), '');
        if (plainPart.isNotEmpty) {
          spans.add(TextSpan(text: plainPart, style: baseStyle));
        }
      }

      final rule = match.group(1) ?? '';
      final content = match.group(2) ?? '';
      final color = _colorForRule(rule, defaultColor);

      spans.add(TextSpan(
        text: content,
        style: baseStyle.copyWith(color: color),
      ));
      lastIndex = match.end;
    }

    if (lastIndex < taggedOrPlainText.length) {
      final remaining = taggedOrPlainText
          .substring(lastIndex)
          .replaceAll(RegExp(r'<[^>]*>'), '');
      if (remaining.isNotEmpty) {
        spans.add(TextSpan(text: remaining, style: baseStyle));
      }
    }

    return spans;
  }

  static String toLatin(String text) {
    return text.replaceAll(RegExp(r'<[^>]*>'), '');
  }
}

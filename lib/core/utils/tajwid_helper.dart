import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TajwidHelper {
  // Status aktif/nonaktif tiap hukum tajwid (default semua aktif)
  static Map<String, bool> activeRules = {
    'ghunnah': true,
    'idgham_ghunnah': true,
    'idgham_wo_ghunnah': true,
    'idgham_shafawi': true,
    'iqlab': true,
    'ikhfa': true,
    'ikhfa_shafawi': true,
    'qalqalah': true,
    'mad_thabii': true,
    'mad_wajib': true,
  };

  static Future<void> loadRulePrefs() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in activeRules.keys) {
      activeRules[key] = prefs.getBool('tajwid_rule_$key') ?? true;
    }
  }

  static Future<void> setRuleEnabled(String key, bool val) async {
    activeRules[key] = val;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('tajwid_rule_$key', val);
  }

  // Konversi angka biasa ke angka Arab-Hindi di dalam simbol akhir ayat bulat menutup
  static String endOfVerseSymbol(int verseNumber) {
    const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    final digits = verseNumber.toString().split('').map((c) => arabicDigits[int.parse(c)]).join();
    return ' \u06DD$digits';
  }

  static Color _colorForRule(String rule, Color defaultColor) {
    switch (rule) {
      case 'ghunnah':
        return (activeRules['ghunnah'] ?? true) ? const Color(0xFFD97724) : defaultColor;
      case 'idgham_ghunnah':
        return (activeRules['idgham_ghunnah'] ?? true) ? const Color(0xFF9C27B0) : defaultColor;
      case 'idgham_wo_ghunnah':
      case 'ham_wasl':
      case 'laam_shamsiyah':
      case 'silent':
        return (activeRules['idgham_wo_ghunnah'] ?? true) ? const Color(0xFF757575) : defaultColor;
      case 'idgham_shafawi':
        return (activeRules['idgham_shafawi'] ?? true) ? const Color(0xFF7CB342) : defaultColor;
      case 'iqlab':
        return (activeRules['iqlab'] ?? true) ? const Color(0xFF039BE5) : defaultColor;
      case 'ikhfa':
        return (activeRules['ikhfa'] ?? true) ? const Color(0xFFE53935) : defaultColor;
      case 'ikhfa_shafawi':
        return (activeRules['ikhfa_shafawi'] ?? true) ? const Color(0xFFEC407A) : defaultColor;
      case 'qalqalah':
        return (activeRules['qalqalah'] ?? true) ? const Color(0xFF2E7D32) : defaultColor;
      case 'madda_normal':
      case 'madda_permissible':
        return (activeRules['mad_thabii'] ?? true) ? const Color(0xFF5E35B1) : defaultColor;
      case 'madda_obligatory':
      case 'madda_necessary':
        return (activeRules['mad_wajib'] ?? true) ? const Color(0xFFB71C1C) : defaultColor;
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
        final plainPart = taggedOrPlainText.substring(lastIndex, match.start).replaceAll(RegExp(r'<[^>]*>'), '');
        if (plainPart.isNotEmpty) spans.add(TextSpan(text: plainPart, style: baseStyle));
      }
      final color = _colorForRule(match.group(1) ?? '', defaultColor);
      spans.add(TextSpan(text: match.group(2) ?? '', style: baseStyle.copyWith(color: color)));
      lastIndex = match.end;
    }

    if (lastIndex < taggedOrPlainText.length) {
      final remaining = taggedOrPlainText.substring(lastIndex).replaceAll(RegExp(r'<[^>]*>'), '');
      if (remaining.isNotEmpty) spans.add(TextSpan(text: remaining, style: baseStyle));
    }
    return spans;
  }

  static String toLatin(String text) => text.replaceAll(RegExp(r'<[^>]*>'), '');
}

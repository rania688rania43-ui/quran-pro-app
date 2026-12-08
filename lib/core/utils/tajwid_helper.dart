import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TajwidHelper {
  static const Map<String, Color> ruleColors = {
    'ghunnah': Color(0xFFD81B60),
    'idgham_ghunnah': Color(0xFF8E24AA),
    'idgham_wo_ghunnah': Color(0xFF546E7A),
    'idgham_shafawi': Color(0xFF689F38),
    'iqlab': Color(0xFF0288D1),
    'ikhfa': Color(0xFFE53935),
    'ikhfa_shafawi': Color(0xFFEC407A),
    'qalqalah': Color(0xFF2E7D32),
    'mad_thabii': Color(0xFFEF6C00),
    'mad_wajib': Color(0xFFC62828),
  };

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

  static Color getRuleColor(String key, Color fallback) {
    if (!(activeRules[key] ?? true)) return fallback;
    return ruleColors[key] ?? fallback;
  }

  static String endOfVerseSymbol(int verseNumber) {
    const arabicDigits = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    final digits = verseNumber.toString().split('').map((c) => arabicDigits[int.parse(c)]).join();
    return ' \u06DD$digits';
  }

  static String _stripTrailingNumber(String text) {
    return text
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'[\s\u06DD\u0660-\u0669\u06F0-\u06F9]+$'), '')
        .trim();
  }

  static List<TextSpan> buildTajwidSpans(String plainKemenagText, TextStyle baseStyle, bool enabled) {
    final defaultColor = baseStyle.color ?? Colors.black;
    final text = _stripTrailingNumber(plainKemenagText);
    if (!enabled || text.isEmpty) {
      return [TextSpan(text: text, style: baseStyle)];
    }
    final rules = <Map<String, dynamic>>[
      {'key': 'mad_wajib', 're': RegExp(r'[\u0621-\u064A][\u064B-\u065F\u0670]*\u0653[\u0621-\u064A]?[\u0651]?')},
      {'key': 'mad_thabii', 're': RegExp(r'[\u0621-\u064A][\u064E\u064F\u0650]?\u0670|[\u0621-\u064A]\u064E\u0627(?![\u064B-\u065F])|[\u0621-\u064A]\u0650\u064Aْ|[\u0621-\u064A]\u064F\u0648ْ')},
      {'key': 'ghunnah', 're': RegExp(r'[نم]\u0651[\u064B-\u0650\u0670]?')},
      {'key': 'iqlab', 're': RegExp(r'(?:ن\u0652?|[\u0621-\u064A][\u064B\u064C\u064D])\s*\u06E2?\s*ب[\u064B-\u0655\u0670]?')},
      {'key': 'idgham_ghunnah', 're': RegExp(r'(?:ن\u0652?|[\u0621-\u064A][\u064B\u064C\u064D]\u0627?)\s+[ينمو]\u0651?[\u064B-\u0650\u0670]?')},
      {'key': 'idgham_wo_ghunnah', 're': RegExp(r'(?:ن\u0652?|[\u0621-\u064A][\u064B\u064C\u064D]\u0627?)\s+[لر]\u0651?[\u064B-\u0650\u0670]?')},
      {'key': 'idgham_shafawi', 're': RegExp(r'م\u0652?\s+م\u0651[\u064B-\u0650\u0670]?')},
      {'key': 'ikhfa_shafawi', 're': RegExp(r'م\u0652?\s+ب[\u064B-\u0655\u0670]?')},
      {'key': 'ikhfa', 're': RegExp(r'(?:ن\u0652?|[\u0621-\u064A][\u064B\u064C\u064D]\u0627?)\s*[تثجدذزسشصضطظفقك][\u064B-\u0655\u0670]?')},
      {'key': 'qalqalah', 're': RegExp(r'[قطبجد](?:\u0652|\u0651(?=$|\s|[\u06D6-\u06DC]))')},
    ];

    final charColors = List<Color?>.filled(text.length, null);
    for (final r in rules) {
      final key = r['key'] as String;
      if (!(activeRules[key] ?? true)) continue;
      final col = ruleColors[key]!;
      final re = r['re'] as RegExp;
      for (final m in re.allMatches(text)) {
        for (int i = m.start; i < m.end; i++) {
          charColors[i] ??= col;
        }
      }
    }

    final spans = <TextSpan>[];
    int segStart = 0;
    Color? currentCol = charColors[0];
    for (int i = 1; i <= text.length; i++) {
      final nextCol = (i < text.length) ? charColors[i] : null;
      if (i == text.length || nextCol != currentCol) {
        final slice = text.substring(segStart, i);
        spans.add(TextSpan(
          text: slice,
          style: currentCol == null ? baseStyle : baseStyle.copyWith(color: currentCol),
        ));
        segStart = i;
        currentCol = nextCol;
      }
    }
    return spans;
  }

  static String toLatin(String text) => text.replaceAll(RegExp(r'<[^>]*>'), '');
}

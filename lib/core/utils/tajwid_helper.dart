import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TajwidHelper {
  static const Map<String, Color> ruleColors = {
    'ghunnah': Color(0xFFF59E0B),
    'idgham_ghunnah': Color(0xFF9C27B0),
    'idgham_wo_ghunnah': Color(0xFF8E8E93),
    'idgham_shafawi': Color(0xFF9CCC65),
    'iqlab': Color(0xFF039BE5),
    'ikhfa': Color(0xFFE53935),
    'ikhfa_shafawi': Color(0xFFF06292),
    'qalqalah': Color(0xFF43A047),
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

  static String _cleanArabicText(String text) {
    return text
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('\u0649\u0654', '\u0626')
        .replaceAll('\u0648\u0654', '\u0624')
        .replaceAll('\u0627\u0654', '\u0623')
        .replaceAll(RegExp(r'[\u0615-\u061E\u0640\u06DC-\u06ED\u08D3-\u08EF\u08F3-\u08FF\u200B-\u200F]'), '')
        .replaceAllMapped(RegExp(r'([\u064B\u064C\u064D\u08F0-\u08F2\u0652\u06E1ن][\u0627\u0649\u06CC]?)\s*[^\s\u06D6-\u06DB\u0621-\u064A\u06A9\u06CC]?\s*(?=[\u06D6-\u06DB]*\s*ب)'), (m) => '${m[1]}')
        .replaceAllMapped(RegExp(r'([\u064B\u064C\u064D\u08F0-\u08F2\u0652\u06E1ن][\u0627\u0649\u06CC]?)\s+([^\s\u06D6-\u06DB])\s+(?=[\u06D6-\u06DB]*\s*ب)'), (m) => '${m[1]}')
        .replaceAllMapped(RegExp(r'(?<!\s)([\u06D6-\u06DC])'), (m) => '\u2009${m[1]}')
        .replaceAll(RegExp(r'[\s\u06DD\u0660-\u0669\u06F0-\u06F9]+$'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  static List<TextSpan> buildTajwidSpans(String plainKemenagText, TextStyle baseStyle, bool enabled) {
    final text = _cleanArabicText(plainKemenagText);
    if (!enabled || text.isEmpty) {
      return [TextSpan(text: text, style: baseStyle)];
    }

    const nunMati = r'ن(?:[\u0652\u06E1]|(?![\u064B-\u0651\u0656\u0657\u0670\u08F0-\u08F2]))';
    const mimMati = r'م(?:[\u0652\u06E1]|(?![\u064B-\u0651\u0656\u0657\u0670\u08F0-\u08F2]))';
    const tanwin = r'[\u0621-\u064A\u0649\u06A9\u06CC]\u0651?[\u064B\u064C\u064D\u08F0-\u08F2][\u0627\u0649\u06CC]?';
    const nunOrTanwin = '(?:$nunMati|$tanwin)';
    const washalGap = r'[\s\u2009\u06D6-\u06DC]*';
    const washalWordGap = r'[\s\u2009\u06D6-\u06DC]+';
    const liveVowel = r'(?![\u0652\u06E1])[\u064B-\u0651\u0656\u0657\u0670]+';
    const nextVowel = r'(?![\u0652\u06E1])[\u064B-\u0651\u0656\u0657\u0670]*';

    final rules = <Map<String, dynamic>>[
      {'key': 'iqlab', 're': RegExp('$nunOrTanwin${washalGap}ب$nextVowel')},
      {'key': 'idgham_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[ينمو\u06CC]$nextVowel')},
      {'key': 'idgham_wo_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[لر]$nextVowel')},
      {'key': 'idgham_shafawi', 're': RegExp('$mimMati${washalWordGap}م$liveVowel')},
      {'key': 'ikhfa_shafawi', 're': RegExp('$mimMati${washalWordGap}ب$nextVowel')},
      {'key': 'ikhfa', 're': RegExp('$nunOrTanwin$washalGap[تثجدذزسشصضطظفقك\u06A9]$nextVowel')},
      {'key': 'ghunnah', 're': RegExp(r'[نم][\u064B-\u0650\u0656\u0657\u0670]{0,2}\u0651[\u064B-\u0650\u0656\u0657\u0670]{0,2}')},
      {'key': 'qalqalah', 're': RegExp(r'[قطبجد](?:[\u0652\u06E1]|[\u064C-\u0651\u0656\u0657]{0,2}(?=$|[\u2009\u06D6-\u06D8\u06DA-\u06DC]))')},
    ];

    final charColors = List<Color?>.filled(text.length, null);
    for (final r in rules) {
      final key = r['key'] as String;
      if (!(activeRules[key] ?? true)) continue;
      final col = ruleColors[key]!;
      final re = r['re'] as RegExp;
      for (final m in re.allMatches(text)) {
        for (int i = m.start; i < m.end; i++) {
          final cu = text.codeUnitAt(i);
          if (cu == 0x2009 || (cu >= 0x06D6 && cu <= 0x06DC)) continue;
          charColors[i] ??= col;
        }
      }
    }

    final baseSize = baseStyle.fontSize ?? 28.0;
    final waqafStyle = baseStyle.copyWith(fontSize: baseSize * 0.72);
    final spans = <TextSpan>[];
    int segStart = 0;
    Color? currentCol = charColors[0];
    bool currentIsWaqaf = text.codeUnitAt(0) >= 0x06D6 && text.codeUnitAt(0) <= 0x06DC;

    for (int i = 1; i <= text.length; i++) {
      final nextCol = (i < text.length) ? charColors[i] : null;
      final nextIsWaqaf = (i < text.length) && (text.codeUnitAt(i) >= 0x06D6 && text.codeUnitAt(i) <= 0x06DC);
      if (i == text.length || nextCol != currentCol || nextIsWaqaf != currentIsWaqaf) {
        final slice = text.substring(segStart, i);
        final st = currentIsWaqaf ? waqafStyle : baseStyle;
        spans.add(TextSpan(
          text: slice,
          style: currentCol == null ? st : st.copyWith(color: currentCol),
        ));
        segStart = i;
        currentCol = nextCol;
        currentIsWaqaf = nextIsWaqaf;
      }
    }
    return spans;
  }
  static String toLatin(String text) => text.replaceAll(RegExp(r'<[^>]*>'), '');
}

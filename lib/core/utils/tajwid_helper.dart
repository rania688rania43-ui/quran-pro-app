import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TajwidHelper {
  static const Map<String, Color> ruleColors = {
    'ghunnah': Color(0xFFE68A00),
    'idgham_ghunnah': Color(0xFF8E24AA),
    'idgham_wo_ghunnah': Color(0xFF9E9E9E),
    'idgham_shafawi': Color(0xFF7CB342),
    'iqlab': Color(0xFF0288D1),
    'ikhfa': Color(0xFFE53935),
    'ikhfa_shafawi': Color(0xFFEC407A),
    'qalqalah': Color(0xFF2E7D32),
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

  static String _cleanArabicText(String text, {bool stripSmallMim = false}) {
    var cleaned = text
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('\u0649\u0654', '\u0626')
        .replaceAll('\u0648\u0654', '\u0624')
        .replaceAll('\u0627\u0654', '\u0623');
    if (stripSmallMim) {
      cleaned = cleaned.replaceAll(RegExp(r'[\u0640\u06E2\u06ED]'), '');
    }
    return cleaned
        .replaceAll(RegExp(r'[\s\u06DD\u0660-\u0669\u06F0-\u06F9]+$'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  static List<Color?> _computeCharColors(String text) {
    const nunMati = r'ن(?:[\u0652\u06E1\u06E2\u06ED]|(?![\u064B-\u0651\u0656\u0657\u0670\u08F0-\u08F2]))[\u06E2\u06ED]?';
    const mimMati = r'م(?:[\u0652\u06E1]|(?![\u064B-\u0651\u0656\u0657\u0670\u08F0-\u08F2]))';
    const tanwin = r'[\u0621-\u064A\u0649\u06A9\u06CC][\u064B\u064C\u064D\u08F0-\u08F2][\u0627\u0649\u06CC\u06E2\u06ED]*';
    const iqlabTrigger = r'(?:ن(?:[\u0652\u06E1\u06E2\u06ED]|(?![\u064B-\u0651\u0656\u0657\u0670\u08F0-\u08F2]))|[\u0621-\u064A\u0649\u06A9\u06CC][\u064B\u064C\u064D\u08F0-\u08F2])[\u0627\u0649\u06CC\u06E2\u06ED\u06D6-\u06DC\s]*';
    const nunOrTanwin = '(?:$nunMati|$tanwin)';
    const washalGap = r'[\s\u06D9\u06E2\u06ED]*';
    const washalWordGap = r'[\s\u06D9\u06E2\u06ED]+';
    const liveVowel = r'(?![\u0652\u06E1])[\u064B-\u0651\u0656\u0657\u0670]+';
    const nextVowel = r'(?![\u0652\u06E1])[\u064B-\u0651\u0656\u0657\u0670]*';

    final rules = <Map<String, dynamic>>[
      {'key': 'iqlab', 're': RegExp('${iqlabTrigger}ب$nextVowel')},
      {'key': 'idgham_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[ينمو\u06CC]$nextVowel')},
      {'key': 'idgham_wo_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[لر]$nextVowel')},
      {'key': 'idgham_shafawi', 're': RegExp('$mimMati${washalWordGap}م$liveVowel')},
      {'key': 'ikhfa_shafawi', 're': RegExp('$mimMati${washalWordGap}ب$nextVowel')},
      {'key': 'ikhfa', 're': RegExp('$nunOrTanwin$washalGap[تثجدذزسشصضطظفقك\u06A9]$nextVowel')},
      {'key': 'ghunnah', 're': RegExp(r'[نم](?:\u0651[\u064B-\u0650\u0656\u0657\u0670]?|[\u064B-\u0650\u0656\u0657\u0670]\u0651)')},
      {'key': 'qalqalah', 're': RegExp(r'[قطبجد](?:[\u0652\u06E1]|[\u064C-\u0651\u0656\u0657]{0,2}(?=$|[\u06D6-\u06D8\u06DA-\u06DC]))')},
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
          if (cu >= 0x06D6 && cu <= 0x06DC) continue;
          charColors[i] ??= col;
        }
      }
    }
    return charColors;
  }

  static List<List<int>> _wordRanges(String s) {
    final ranges = <List<int>>[];
    int start = -1;
    for (int i = 0; i < s.length; i++) {
      final ch = s[i];
      if (ch == ' ') {
        if (start != -1) {
          ranges.add([start, i]);
          start = -1;
        }
      } else {
        start = (start == -1) ? i : start;
      }
    }
    if (start != -1) ranges.add([start, s.length]);
    return ranges;
  }

  static List<TextSpan> buildTajwidSpans(String plainKemenagText, TextStyle baseStyle, bool enabled, {String? uthmaniReferenceText}) {
    final useRef = uthmaniReferenceText != null && uthmaniReferenceText.isNotEmpty && uthmaniReferenceText != plainKemenagText;
    final text = _cleanArabicText(plainKemenagText, stripSmallMim: useRef);
    if (!enabled || text.isEmpty) {
      return [TextSpan(text: text, style: baseStyle)];
    }

    final charColors = _computeCharColors(text);
    if (useRef) {
      final refText = _cleanArabicText(uthmaniReferenceText);
      final refColors = _computeCharColors(refText);
      final dispWords = _wordRanges(text);
      final refWords = _wordRanges(refText);
      if (dispWords.length == refWords.length) {
        for (int w = 0; w < dispWords.length; w++) {
          final dw = dispWords[w];
          final rw = refWords[w];
          final dLen = dw[1] - dw[0];
          final rLen = rw[1] - rw[0];
          if (dLen <= 0 || rLen <= 0) continue;
          for (int k = 0; k < dLen; k++) {
            final cu = text.codeUnitAt(dw[0] + k);
            if (cu >= 0x06D6 && cu <= 0x06DC) continue;
            if (charColors[dw[0] + k] == null) {
              final rk = ((k * rLen) / dLen).floor().clamp(0, rLen - 1);
              charColors[dw[0] + k] = refColors[rw[0] + rk];
            }
          }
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

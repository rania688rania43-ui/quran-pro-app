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
        .replaceAll(RegExp(r'[\s\u06DD\u0660-\u0669\u06F0-\u06F9]+$'), '')
        .trim();
  }

  static InlineSpan _buildWaqafSpan(String waqafText, TextStyle waqafStyle, double baseSize) {
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        offset: Offset(-baseSize * 0.08, -baseSize * 0.18),
        child: Padding(
          padding: EdgeInsets.only(right: baseSize * 0.14, left: baseSize * 0.06),
          child: Text(
            waqafText.trim(),
            textDirection: TextDirection.rtl,
            style: waqafStyle.copyWith(height: 1.0),
          ),
        ),
      ),
    );
  }

  static List<InlineSpan> buildTajwidSpans(String plainKemenagText, TextStyle baseStyle, bool enabled) {
    final text = _cleanArabicText(plainKemenagText);
    if (text.isEmpty) {
      return [TextSpan(text: text, style: baseStyle)];
    }

    const vowelMarks = r'\u064B-\u0651\u0653-\u0657\u0670\u06E4\u06E5\u06E6\u08F0-\u08F2';
    // Pada Utsmani, sukun kepala kha (\u06E1) di atas nun/mim adalah tanda Izhar (jelas), bukan Idgham/Ikhfa.
    const nunMati = 'ن(?:\\u0652|(?![$vowelMarks\\u06E1]))';
    const mimMati = 'م(?:\\u0652|(?![$vowelMarks\\u06E1]))';
    const baseLetter = r'[\u0621-\u064A\u0649\u0671\u06A9\u06CC]';
    const tanwin = '$baseLetter(?:\\u0651|[\\u0653-\\u0655])*?[\\u064B\\u064C\\u064D\\u08F0-\\u08F2](?:[\\u0627\\u0649\\u06CC\\u0670](?=\$|[\\s\\u06D6-\\u06DC]))?';
    const nunOrTanwin = '(?:$nunMati|$tanwin)';
    const washalGap = r'[\s\u0640\u0653-\u0655\u0670\u06D6-\u06ED\u08D3-\u08EF\u08F3-\u08FF]*';
    const washalWordGap = r'[\s\u0640\u0653-\u0655\u0670\u06D6-\u06ED\u08D3-\u08EF\u08F3-\u08FF]+';
    const liveVowel = '(?![\\u0652\\u06E1])[$vowelMarks]+';

    final rules = <Map<String, dynamic>>[
      {'key': 'iqlab', 're': RegExp('(?:$nunMati[\\u06E2\\u06ED]?|ن[\\u06E2\\u06ED]|$tanwin|$baseLetter\\u0651?[\\u064E\\u064F\\u0650][\\u06E2\\u06ED])[^\\u0621-\\u064A\\u0671\\u06A9\\u06CC]*ب$liveVowel')},
      {'key': 'idgham_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[ينمو\u06CC]$liveVowel')},
      {'key': 'idgham_wo_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[لر]$liveVowel')},
      {'key': 'idgham_shafawi', 're': RegExp('$mimMati${washalWordGap}م$liveVowel')},
      {'key': 'ikhfa_shafawi', 're': RegExp('$mimMati${washalWordGap}ب$liveVowel')},
      {'key': 'ikhfa', 're': RegExp('$nunOrTanwin$washalGap[تثجدذزسشصضطظفقك\u06A9]$liveVowel')},
      {'key': 'ghunnah', 're': RegExp(r'[نم][\u064B-\u0650\u0653-\u0657\u0670]{0,2}\u0651[\u064B-\u0650\u0653-\u0657\u0670]{0,2}')},
      // Qalqalah hanya saat sukun (\u0652/\u06E1) atau waqaf di akhir ayat/tanda waqaf berhenti (bukan spasi kata biasa)
      {'key': 'qalqalah', 're': RegExp(r'[قطبجد](?:[\u0652\u06E1]|[\u064C-\u0651\u0653-\u0657\u0670]{0,2}(?=$|[\u06D6-\u06D8\u06DA-\u06DB]))')},
    ];

    final stopWaqafRe = RegExp(r'[\u0615\u06D6\u06D7\u06D8\u06DA\u06DB\u06DC]');
    final charColors = List<Color?>.filled(text.length, null);
    if (enabled) {
      for (final r in rules) {
        final key = r['key'] as String;
        if (!(activeRules[key] ?? true)) continue;
        final col = ruleColors[key]!;
        final re = r['re'] as RegExp;
        for (final m in re.allMatches(text)) {
          final slice = text.substring(m.start, m.end);
          if (stopWaqafRe.hasMatch(slice)) continue;
          for (int i = m.start; i < m.end; i++) {
            final cu = text.codeUnitAt(i);
            if (cu == 0x0020 || cu == 0x2009 || (cu >= 0x06D6 && cu <= 0x06DC)) continue;
            charColors[i] ??= col;
          }
        }
      }
    }

    final baseSize = baseStyle.fontSize ?? 28.0;
    final waqafStyle = baseStyle.copyWith(fontSize: baseSize * 0.70);
    final spans = <InlineSpan>[];
    int segStart = 0;
    Color? currentCol = charColors[0];
    bool currentIsWaqaf = text.codeUnitAt(0) >= 0x06D6 && text.codeUnitAt(0) <= 0x06DC;

    for (int i = 1; i <= text.length; i++) {
      final nextCol = (i < text.length) ? charColors[i] : null;
      final nextIsWaqaf = (i < text.length) && (text.codeUnitAt(i) >= 0x06D6 && text.codeUnitAt(i) <= 0x06DC);
      if (i == text.length || nextCol != currentCol || nextIsWaqaf != currentIsWaqaf) {
        final slice = text.substring(segStart, i);
        if (currentIsWaqaf) {
          spans.add(_buildWaqafSpan(slice, waqafStyle, baseSize));
        } else {
          final spanColor = currentCol ?? baseStyle.color;
          spans.add(TextSpan(
            text: slice,
            style: baseStyle.copyWith(color: spanColor),
          ));
        }
        segStart = i;
        currentCol = nextCol;
        currentIsWaqaf = nextIsWaqaf;
      }
    }
    return spans;
  }
  static String toLatin(String text) => text.replaceAll(RegExp(r'<[^>]*>'), '').trim();
}

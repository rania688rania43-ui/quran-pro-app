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

    const nunMati = r'ن(?:[\u0652\u06E1]|(?![\u064B-\u0651\u0653\u0656\u0657\u0670\u06E4\u08F0-\u08F2]))';
    const mimMati = r'م(?:[\u0652\u06E1]|(?![\u064B-\u0651\u0656\u0657\u0670\u08F0-\u08F2]))';
    const tanwin = r'[\u0621-\u064A\u0649\u0671\u06A9\u06CC]\u0651?[\u064B\u064C\u064D\u08F0-\u08F2][\u0627\u0649\u06CC]?';
    const nunOrTanwin = '(?:$nunMati|$tanwin)';
    const washalGap = r'[\s\u0640\u06D6-\u06ED\u08D3-\u08EF\u08F3-\u08FF]*';
    const washalWordGap = r'[\s\u0640\u06D6-\u06ED\u08D3-\u08EF\u08F3-\u08FF]+';
    const liveVowel = r'(?![\u0652\u06E1])[\u064B-\u0651\u0656\u0657\u0670]+';
    const nextVowel = r'(?![\u0652\u06E1])[\u064B-\u0651\u0656\u0657\u0670]*';

    final rules = <Map<String, dynamic>>[
      {'key': 'iqlab', 're': RegExp('(?:ن[\\u0652\\u06E1\\u06E2\\u06ED]?|$tanwin)[^\\u0621-\\u064A\\u0671\\u06A9\\u06CC]*ب$nextVowel')},
      {'key': 'idgham_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[ينمو\u06CC]$nextVowel')},
      {'key': 'idgham_wo_ghunnah', 're': RegExp('$nunOrTanwin$washalWordGap[لر]$nextVowel')},
      {'key': 'idgham_shafawi', 're': RegExp('$mimMati${washalWordGap}م$liveVowel')},
      {'key': 'ikhfa_shafawi', 're': RegExp('$mimMati${washalWordGap}ب$nextVowel')},
      {'key': 'ikhfa', 're': RegExp('$nunOrTanwin$washalGap[تثجدذزسشصضطظفقك\u06A9]$nextVowel')},
      {'key': 'ghunnah', 're': RegExp(r'[نم][\u064B-\u0650\u0656\u0657\u0670]{0,2}\u0651[\u064B-\u0650\u0656\u0657\u0670]{0,2}')},
      {'key': 'qalqalah', 're': RegExp(r'[قطبجد](?:[\u0652\u06E1]|[\u064C-\u0651\u0656\u0657]{0,2}(?=$|[\u2009\u06D6-\u06D8\u06DA-\u06DC]))')},
    ];

    final charColors = List<Color?>.filled(text.length, null);
    if (enabled) {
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
          spans.add(TextSpan(
            text: slice,
            style: currentCol == null ? baseStyle : baseStyle.copyWith(color: currentCol),
          ));
        }
        segStart = i;
        currentCol = nextCol;
        currentIsWaqaf = nextIsWaqaf;
      }
    }
    return spans;
  }
  static String toLatin(String rawLatin, {String? arabicSource}) {
    if (arabicSource != null && arabicSource.trim().isNotEmpty) {
      return _arabicToIndonesianLatin(arabicSource);
    }
    return rawLatin
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('AA', "'a")
        .replaceAll('ee', 'ii')
        .replaceAll('oo', 'uu')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  static String _arabicToIndonesianLatin(String rawArabic) {
    var s = rawArabic
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll(RegExp(r'[\u0615-\u061E\u06D6-\u06ED\u08D3-\u08EF\u08F3-\u08FF\u06DD\u0660-\u0669\u06F0-\u06F9]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    s = s
        .replaceAll('بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ', 'bismillaahir-rahmaanir-rahiim')
        .replaceAll('بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ', 'bismillaahir-rahmaanir-rahiim')
        .replaceAll('اللّٰهُ', 'allaahu')
        .replaceAll('اللّٰهِ', 'allaahi')
        .replaceAll('اللّٰهَ', 'allaaha')
        .replaceAll('ٱللَّهُ', 'allaahu')
        .replaceAll('ٱللَّهِ', 'allaahi')
        .replaceAll('ٱللَّهَ', 'allaaha')
        .replaceAll('لِلّٰهِ', 'lillaahi')
        .replaceAll('لِلَّهِ', 'lillaahi');

    const mapLetter = <String, String>{
      'ا': '',
      'ٱ': '',
      'أ': "'",
      'إ': "'",
      'آ': "'aa",
      'ؤ': "'",
      'ئ': "'",
      'ء': "'",
      'ب': 'b',
      'ت': 't',
      'ث': 'ṡ',
      'ج': 'j',
      'ح': 'ḥ',
      'خ': 'kh',
      'د': 'd',
      'ذ': 'ż',
      'ر': 'r',
      'ز': 'z',
      'س': 's',
      'ش': 'sy',
      'ص': 'ṣ',
      'ض': 'ḍ',
      'ط': 'ṭ',
      'ظ': 'ẓ',
      'ع': "'",
      'غ': 'gh',
      'ف': 'f',
      'ق': 'q',
      'ك': 'k',
      'ک': 'k',
      'ل': 'l',
      'م': 'm',
      'ن': 'n',
      'ه': 'h',
      'ة': 'h',
      'و': 'w',
      'ي': 'y',
      'ى': 'aa',
      'ی': 'y',
    };

    const sunLetters = {'ت', 'ث', 'د', 'ذ', 'ر', 'ز', 'س', 'ش', 'ص', 'ض', 'ط', 'ظ', 'ل', 'ن'};
    const ikhfaChars = {'ت', 'ث', 'ج', 'د', 'ذ', 'ز', 'س', 'ش', 'ص', 'ض', 'ط', 'ظ', 'ف', 'ق', 'ك', 'ک'};
    const idghamGhunnahChars = {'ي', 'ی', 'ن', 'م', 'و'};
    const idghamWoChars = {'ل', 'ر'};

    final words = s.split(' ');
    final outWords = <String>[];

    for (int w = 0; w < words.length; w++) {
      var word = words[w];
      if (word.isEmpty) continue;
      if (RegExp(r'^[a-zA-Z\-\x27]+$').hasMatch(word)) {
        outWords.add(word);
        continue;
      }

      String? nextFirstLetter;
      if (w + 1 < words.length) {
        final nw = words[w + 1];
        for (int k = 0; k < nw.length; k++) {
          if (mapLetter.containsKey(nw[k]) && nw[k] != 'ا' && nw[k] != 'ٱ') {
            nextFirstLetter = nw[k];
            break;
          }
        }
      }

      final buf = StringBuffer();
      int i = 0;
      while (i < word.length) {
        final ch = word[i];
        if ((ch == 'ا' || ch == 'ٱ') && i == 0 && word.length > 2 && word[1] == 'ل') {
          int afterLam = 2;
          while (afterLam < word.length && (word[afterLam] == '\u0652' || word[afterLam] == '\u06E1')) {
            afterLam++;
          }
          final third = afterLam < word.length ? word[afterLam] : '';
          if (sunLetters.contains(third)) {
            final assimilated = mapLetter[third] ?? '';
            buf.write('a$assimilated');
            i = afterLam;
            continue;
          } else {
            buf.write('al-');
            i = afterLam;
            continue;
          }
        }

        final base = mapLetter[ch];
        if (base == null) {
          i++;
          continue;
        }

        bool shadda = false;
        String? vowel;
        String? tanwinType;
        bool sukun = false;
        bool maddah = false;

        int j = i + 1;
        while (j < word.length && !mapLetter.containsKey(word[j])) {
          final d = word[j];
          if (d == '\u0651') shadda = true;
          if (d == '\u0652' || d == '\u06E1') sukun = true;
          if (d == '\u0653' || d == '\u06E4') maddah = true;
          if (d == '\u064E' || d == '\u0670') vowel = 'a';
          if (d == '\u0650' || d == '\u0656') vowel = 'i';
          if (d == '\u064F' || d == '\u0657') vowel = 'u';
          if (d == '\u064B' || d == '\u08F0') {
            vowel = 'a';
            tanwinType = 'an';
          }
          if (d == '\u064D' || d == '\u08F2') {
            vowel = 'i';
            tanwinType = 'in';
          }
          if (d == '\u064C' || d == '\u08F1') {
            vowel = 'u';
            tanwinType = 'un';
          }
          j++;
        }

        if ((ch == 'ا' || ch == 'ٱ' || ch == 'ى') && vowel == null && tanwinType == null && !shadda) {
          i = j;
          continue;
        }

        String? nextInWord;
        if (j < word.length) nextInWord = word[j];

        if (shadda && base.isNotEmpty) {
          buf.write(base);
        }

        if (ch == 'ن' && (sukun || (vowel == null && tanwinType == null))) {
          final target = nextInWord ?? nextFirstLetter;
          if (target == 'ب') {
            buf.write('m');
          } else if (target != null && idghamGhunnahChars.contains(target) && nextInWord == null) {
            buf.write(mapLetter[target] ?? 'n');
          } else if (target != null && idghamWoChars.contains(target) && nextInWord == null) {
            buf.write(mapLetter[target] ?? '');
          } else if (target != null && ikhfaChars.contains(target)) {
            buf.write('ng');
          } else {
            buf.write('n');
          }
          i = j;
          continue;
        }

        buf.write(base);

        if (tanwinType != null) {
          final vChar = tanwinType[0];
          final target = nextFirstLetter;
          if (target == 'ب') {
            buf.write('${vChar}m');
          } else if (target != null && idghamGhunnahChars.contains(target)) {
            buf.write('$vChar${mapLetter[target] ?? 'n'}');
          } else if (target != null && idghamWoChars.contains(target)) {
            buf.write('$vChar${mapLetter[target] ?? ''}');
          } else if (target != null && ikhfaChars.contains(target)) {
            buf.write('${vChar}ng');
          } else {
            buf.write(tanwinType);
          }
        } else if (vowel != null) {
          bool isLong = false;
          if (vowel == 'a' && j < word.length && (word[j] == 'ا' || word[j] == 'ى')) {
            final afterA = (j + 1 < word.length) ? word[j + 1] : '';
            if (!mapLetter.containsKey(afterA) && afterA != '\u0652' && afterA != '\u06E1') {
              isLong = true;
              j++;
            }
          } else if (vowel == 'i' && j < word.length && (word[j] == 'ي' || word[j] == 'ی')) {
            final afterY = (j + 1 < word.length) ? word[j + 1] : '';
            if (afterY == '\u0652' || afterY == '\u06E1' || !mapLetter.containsKey(afterY)) {
              isLong = true;
              j++;
              if (j < word.length && (word[j] == '\u0652' || word[j] == '\u06E1')) j++;
            }
          } else if (vowel == 'u' && j < word.length && word[j] == 'و') {
            final afterW = (j + 1 < word.length) ? word[j + 1] : '';
            if (afterW == '\u0652' || afterW == '\u06E1' || !mapLetter.containsKey(afterW)) {
              isLong = true;
              j++;
              if (j < word.length && (word[j] == '\u0652' || word[j] == '\u06E1')) j++;
            }
          }
          if (word.substring(i, j).contains('\u0670') || word.substring(i, j).contains('\u0656') || word.substring(i, j).contains('\u0657')) {
            isLong = true;
          }
          buf.write(isLong || maddah ? '$vowel$vowel' : vowel);
        }

        i = j;
      }

      var rendered = buf.toString();
      if (w == words.length - 1) {
        rendered = rendered
            .replaceAll(RegExp(r'(an|in|un)$'), '')
            .replaceAll(RegExp(r'[aiu]$'), '');
      }
      if (rendered.isNotEmpty) outWords.add(rendered);
    }

    return outWords.join(' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  }
}

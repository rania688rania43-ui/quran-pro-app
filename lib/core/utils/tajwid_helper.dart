import 'package:flutter/material.dart';

class TajwidHelper {
  static List<TextSpan> buildTajwidSpans(String text, TextStyle baseStyle, bool enabled) {
    if (!enabled) return [TextSpan(text: text, style: baseStyle)];

    final pattern = RegExp(
      r'([نم]ّ[\u064B-\u0652]*)|' // 1. Ghunnah (Nun/Mim Tasydid)
      r'(نْ[\s]*[ب]|[\u064B\u064C\u064D][\s]*[ب])|' // 2. Iqlab
      r'(نْ[\s]*[تثجدذزسشصضطظفقك]|[\u064B\u064C\u064D][\s]*[تثجدذزسشصضطظفقك])|' // 3. Ikhfa
      r'(نْ[\s]*[ينمو]|[\u064B\u064C\u064D][\s]*[ينمو])|' // 4. Idgham Bighunnah
      r'([قطبجد]ْ)', // 5. Qalqalah Sukun
    );

    final spans = <TextSpan>[];
    int lastEnd = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: text.substring(lastEnd, match.start), style: baseStyle));
      }

      Color tajwidColor = baseStyle.color ?? Colors.black;
      if (match.group(1) != null) {
        tajwidColor = const Color(0xFFD81B60); // Ghunnah (Magenta/Pink Tua)
      } else if (match.group(2) != null) {
        tajwidColor = const Color(0xFF0288D1); // Iqlab (Biru)
      } else if (match.group(3) != null) {
        tajwidColor = const Color(0xFF2E7D32); // Ikhfa (Hijau)
      } else if (match.group(4) != null) {
        tajwidColor = const Color(0xFF00897B); // Idgham Bighunnah (Toska)
      } else if (match.group(5) != null) {
        tajwidColor = const Color(0xFFE65100); // Qalqalah (Oranye)
      }

      spans.add(TextSpan(
        text: match.group(0),
        style: baseStyle.copyWith(color: tajwidColor, fontWeight: FontWeight.w600),
      ));
      lastEnd = match.end;
    }

    if (lastEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastEnd), style: baseStyle));
    }
    return spans;
  }

  static String toLatin(String arabic) {
    const map = {
      'ا': 'a', 'أ': 'a', 'إ': 'i', 'آ': 'aa', 'ٱ': 'a',
      'ب': 'b', 'ت': 't', 'ث': 'ts', 'ج': 'j', 'ح': 'h',
      'خ': 'kh', 'د': 'd', 'ذ': 'dz', 'ر': 'r', 'ز': 'z',
      'س': 's', 'ش': 'sy', 'ص': 'sh', 'ض': 'dl', 'ط': 'th',
      'ظ': 'zh', 'ع': '\'', 'غ': 'gh', 'ف': 'f', 'ق': 'q',
      'ك': 'k', 'ل': 'l', 'م': 'm', 'ن': 'n', 'ه': 'h',
      'و': 'w', 'ي': 'y', 'ى': 'a', 'ة': 'h', 'ء': '\'',
      'َ': 'a', 'ِ': 'i', 'ُ': 'u', 'ً': 'an', 'ٍ': 'in',
      'ٌ': 'un', 'ْ': '', 'ّ': '', 'ٰ': 'a', 'ـ': '',
    };
    final buf = StringBuffer();
    for (int i = 0; i < arabic.length; i++) {
      final ch = arabic[i];
      if (map.containsKey(ch)) {
        buf.write(map[ch]);
      } else if (ch == ' ') {
        buf.write(' ');
      }
    }
    return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}

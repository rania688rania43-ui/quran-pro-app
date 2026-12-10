import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';

class AppLang {
  static final ValueNotifier<String> currentCode = ValueNotifier<String>('id');
  static final ValueNotifier<String> translationLang = ValueNotifier<String>('id');

  static const List<Map<String, dynamic>> supportedLanguages = [
    {'code': 'id', 'name': 'Bahasa Indonesia', 'native': 'Indonesia', 'quranComId': 33, 'edition': 'Kemenag RI'},
    {'code': 'en', 'name': 'English', 'native': 'English', 'quranComId': 20, 'edition': 'Saheeh International'},
    {'code': 'ar', 'name': 'Arabic', 'native': 'العربية', 'quranComId': 16, 'edition': 'التفسير الميسر'},
    {'code': 'ms', 'name': 'Malay', 'native': 'Bahasa Melayu', 'quranComId': 39, 'edition': 'Abdullah Basmeih'},
    {'code': 'tr', 'name': 'Turkish', 'native': 'Türkçe', 'quranComId': 77, 'edition': 'Diyanet İşleri'},
    {'code': 'ur', 'name': 'Urdu', 'native': 'اردو', 'quranComId': 97, 'edition': 'فتح محمد جالندھری'},
  ];

  static Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    String? saved = prefs.getString('app_lang_code');
    if (saved == null || saved.isEmpty) {
      final sysCode = PlatformDispatcher.instance.locale.languageCode.toLowerCase();
      final supported = supportedLanguages.map((e) => e['code'] as String).toList();
      saved = supported.contains(sysCode) ? sysCode : 'en';
      await prefs.setString('app_lang_code', saved);
    }
    currentCode.value = saved;
    translationLang.value = prefs.getString('translation_lang_code') ?? saved;
  }

  static Future<void> setLanguage(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_lang_code', code);
    currentCode.value = code;
  }

  static Future<void> setTranslationLanguage(String code, {void Function(String)? onStatus}) async {
    final prefs = await SharedPreferences.getInstance();
    if (code == 'id') {
      await prefs.setString('translation_lang_code', 'id');
      translationLang.value = 'id';
      return;
    }

    final alreadyDownloaded = prefs.getBool('trans_downloaded_$code') ?? false;
    if (!alreadyDownloaded) {
      final info = supportedLanguages.firstWhere((e) => e['code'] == code, orElse: () => supportedLanguages[1]);
      final qId = info['quranComId'] as int;
      onStatus?.call('Mengunduh terjemahan ${info['native']}...');
      final dot = String.fromCharCode(46);
      final host = 'api' + dot + 'quran' + dot + 'com';
      final uri = Uri.parse('https://$host/api/v4/quran/translations/$qId');
      final resp = await http.get(uri, headers: {'User-Agent': 'QuranDigitalApp/1.0'}).timeout(const Duration(seconds: 35));
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final list = data['translations'] as List<dynamic>? ?? [];
      final db = await DatabaseHelper.instance.database;
      try {
        await db.execute('ALTER TABLE verses ADD COLUMN trans_$code TEXT');
      } catch (_) {}
      final rows = await db.rawQuery('SELECT id FROM verses ORDER BY id ASC');
      final batch = db.batch();
      for (int i = 0; i < list.length && i < rows.length; i++) {
        final rawText = (list[i]['text'] ?? '').toString().replaceAll(RegExp(r'<[^>]*>'), '').trim();
        batch.rawUpdate('UPDATE verses SET trans_$code = ? WHERE id = ?', [rawText, rows[i]['id']]);
      }
      await batch.commit(noResult: true);
      await prefs.setBool('trans_downloaded_$code', true);
    }

    await prefs.setString('translation_lang_code', code);
    translationLang.value = code;
  }

  static bool get isRtl => currentCode.value == 'ar' || currentCode.value == 'ur';

  static String t(String key) {
    final lang = currentCode.value;
    return _dict[lang]?[key] ?? _dict['en']?[key] ?? _dict['id']?[key] ?? key;
  }
  static const Map<String, Map<String, String>> _dict = {
    'id': {
      'app_title': "Al-Qur'an Digital",
      'tab_quran': 'Al-Quran',
      'tab_prayer': 'Shalat',
      'tab_qibla': 'Kiblat',
      'tab_doa': 'Doa',
      'tab_bookmark': 'Bookmark',
      'last_read': 'Terakhir Baca',
      'continue_read': 'Lanjutkan Membaca',
      'search_hint': 'Cari surah, nomor, atau terjemahan...',
      'surah': 'Surah',
      'juz': 'Juz',
      'page': 'Halaman',
      'verses': 'Ayat',
      'next_prayer': 'Berikutnya',
      'city': 'Kota',
      'test_adhan': 'Tes Adzan',
      'test_notif': 'Tes Notifikasi',
      'stop': 'Stop',
      'ongoing': 'Sedang berlangsung',
      'passed': 'Sudah lewat',
      'reading_settings': 'Pengaturan Baca & Audio',
      'arabic_size': 'Ukuran Huruf Arab',
      'rasm_type': 'Jenis Penulisan (Rasm)',
      'reciter': 'Qari Murattal',
      'tajwid_color': 'Tajwid Berwarna',
      'tajwid_guide': 'Pengaturan & Panduan Hukum Tajwid',
      'show_latin': 'Tampilkan Teks Latin',
      'show_translation': 'Tampilkan Terjemahan',
      'translation_lang': 'Bahasa Terjemahan',
      'app_language': 'Bahasa Aplikasi',
      'close': 'Tutup',
    },
    'en': {
      'app_title': 'Digital Quran',
      'tab_quran': 'Quran',
      'tab_prayer': 'Prayer',
      'tab_qibla': 'Qibla',
      'tab_doa': 'Duas',
      'tab_bookmark': 'Bookmarks',
      'last_read': 'Last Read',
      'continue_read': 'Continue Reading',
      'search_hint': 'Search surah, number, or translation...',
      'surah': 'Surah',
      'juz': 'Juz',
      'page': 'Page',
      'verses': 'Verses',
      'next_prayer': 'Next',
      'city': 'City',
      'test_adhan': 'Test Adhan',
      'test_notif': 'Test Alert',
      'stop': 'Stop',
      'ongoing': 'Ongoing',
      'passed': 'Passed',
      'reading_settings': 'Reading & Audio Settings',
      'arabic_size': 'Arabic Font Size',
      'rasm_type': 'Script Type (Rasm)',
      'reciter': 'Reciter (Qari)',
      'tajwid_color': 'Color Coded Tajweed',
      'tajwid_guide': 'Tajweed Rules & Color Guide',
      'show_latin': 'Show Transliteration',
      'show_translation': 'Show Translation',
      'translation_lang': 'Translation Language',
      'app_language': 'App Language',
      'close': 'Close',
    },
    'ar': {
      'app_title': 'القرآن الكريم',
      'tab_quran': 'القرآن',
      'tab_prayer': 'الصلاة',
      'tab_qibla': 'القبلة',
      'tab_doa': 'الأدعية',
      'tab_bookmark': 'المحفوظات',
      'last_read': 'آخر قراءة',
      'continue_read': 'متابعة القراءة',
      'search_hint': 'ابحث عن سورة أو رقم أو آية...',
      'surah': 'سورة',
      'juz': 'جزء',
      'page': 'صفحة',
      'verses': 'آيات',
      'next_prayer': 'الصلاة القادمة',
      'city': 'المدينة',
      'test_adhan': 'تجربة الأذان',
      'test_notif': 'تجربة التنبيه',
      'stop': 'إيقاف',
      'ongoing': 'الوقت الحالي',
      'passed': 'انتهى الوقت',
      'reading_settings': 'إعدادات القراءة والصوت',
      'arabic_size': 'حجم الخط العربي',
      'rasm_type': 'نوع الرسم',
      'reciter': 'القارئ',
      'tajwid_color': 'أحكام التجويد الملونة',
      'tajwid_guide': 'دليل وألوان التجويد',
      'show_latin': 'إظهار النطق اللاتيني',
      'show_translation': 'إظهار التفسير / الترجمة',
      'translation_lang': 'لغة التفسير والترجمة',
      'app_language': 'لغة التطبيق',
      'close': 'إغلاق',
    },
    'ms': {
      'app_title': 'Al-Quran Digital',
      'tab_quran': 'Al-Quran',
      'tab_prayer': 'Solat',
      'tab_qibla': 'Kiblat',
      'tab_doa': 'Doa',
      'tab_bookmark': 'Penanda',
      'last_read': 'Bacaan Terakhir',
      'continue_read': 'Sambung Bacaan',
      'search_hint': 'Cari surah, nombor, atau terjemahan...',
      'surah': 'Surah',
      'juz': 'Juzuk',
      'page': 'Muka Surat',
      'verses': 'Ayat',
      'next_prayer': 'Seterusnya',
      'city': 'Bandar',
      'test_adhan': 'Uji Azan',
      'test_notif': 'Uji Notifikasi',
      'stop': 'Henti',
      'ongoing': 'Sedang berlangsung',
      'passed': 'Telah berlalu',
      'reading_settings': 'Tetapan Bacaan & Audio',
      'arabic_size': 'Saiz Tulisan Arab',
      'rasm_type': 'Jenis Penulisan (Rasm)',
      'reciter': 'Qari Bacaan',
      'tajwid_color': 'Tajwid Berwarna',
      'tajwid_guide': 'Panduan Hukum Tajwid',
      'show_latin': 'Papar Teks Rumi',
      'show_translation': 'Papar Terjemahan',
      'translation_lang': 'Bahasa Terjemahan',
      'app_language': 'Bahasa Aplikasi',
      'close': 'Tutup',
    },
    'tr': {
      'app_title': "Dijital Kur'an",
      'tab_quran': "Kur'an",
      'tab_prayer': 'Namaz',
      'tab_qibla': 'Kıble',
      'tab_doa': 'Dualar',
      'tab_bookmark': 'Yer İmleri',
      'last_read': 'Son Okunan',
      'continue_read': 'Okumaya Devam Et',
      'search_hint': 'Sure, numara veya meal ara...',
      'surah': 'Sure',
      'juz': 'Cüz',
      'page': 'Sayfa',
      'verses': 'Ayet',
      'next_prayer': 'Sonraki',
      'city': 'Şehir',
      'test_adhan': 'Ezanı Dene',
      'test_notif': 'Bildirimi Dene',
      'stop': 'Durdur',
      'ongoing': 'Şu anki vakit',
      'passed': 'Vakit geçti',
      'reading_settings': 'Okuma ve Ses Ayarları',
      'arabic_size': 'Arapça Yazı Boyutu',
      'rasm_type': 'Yazım Türü (Rasm)',
      'reciter': 'Kari (Hafız)',
      'tajwid_color': 'Renkli Tecvid',
      'tajwid_guide': 'Tecvid Kuralları Rehberi',
      'show_latin': 'Latince Okunuşu Göster',
      'show_translation': 'Meali Göster',
      'translation_lang': 'Meal Dili',
      'app_language': 'Uygulama Dili',
      'close': 'Kapat',
    },
    'ur': {
      'app_title': 'ڈیجیٹل قرآن',
      'tab_quran': 'قرآن',
      'tab_prayer': 'نماز',
      'tab_qibla': 'قبلہ',
      'tab_doa': 'دعائیں',
      'tab_bookmark': 'بک مارکس',
      'last_read': 'آخری تلاوت',
      'continue_read': 'تلاوت جاری رکھیں',
      'search_hint': 'سورت، نمبر یا ترجمہ تلاش کریں...',
      'surah': 'سورت',
      'juz': 'پارہ',
      'page': 'صفحہ',
      'verses': 'آیات',
      'next_prayer': 'اگلی نماز',
      'city': 'شہر',
      'test_adhan': 'اذان ٹیسٹ',
      'test_notif': 'اطلاع ٹیسٹ',
      'stop': 'روکیں',
      'ongoing': 'جاری وقت',
      'passed': 'وقت گزر گیا',
      'reading_settings': 'تلاوت اور آڈیو ترتیبات',
      'arabic_size': 'عربی خط کا سائز',
      'rasm_type': 'رسم الخط',
      'reciter': 'قاری',
      'tajwid_color': 'رنگین تجوید',
      'tajwid_guide': 'تجوید کے قواعد',
      'show_latin': 'رومن تلفظ دکھائیں',
      'show_translation': 'ترجمہ دکھائیں',
      'translation_lang': 'ترجمہ کی زبان',
      'app_language': 'ایپ کی زبان',
      'close': 'بند کریں',
    },
  };
}

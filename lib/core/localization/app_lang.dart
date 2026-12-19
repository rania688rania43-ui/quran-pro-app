import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/database_helper.dart';

class AppLang {
  // Ubah menjadi true jika fitur iklan sudah diaktifkan nanti (otomatis ubah teks 18 bahasa & bebaskan iklan pemilik Kartu Emas)
  static bool adsEnabled = false;

  static final ValueNotifier<String> currentCode = ValueNotifier<String>('id');
  static final ValueNotifier<String> translationLang = ValueNotifier<String>('id');
  static final ValueNotifier<bool> isAdFree = ValueNotifier<bool>(false);
  static final Map<String, List<String>> _memTranslations = {};

  static String? getCachedVerseTranslation(String code, int verseIndexZeroBased) {
    final list = _memTranslations[code];
    if (list == null || verseIndexZeroBased < 0 || verseIndexZeroBased >= list.length) {
      return null;
    }
    final txt = list[verseIndexZeroBased];
    return txt.isNotEmpty ? txt : null;
  }

  static Future<void> _ensureMemTranslationLoaded(String code) async {
    if (code == 'id' || _memTranslations.containsKey(code)) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/trans_cache_$code.json');
      if (await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw) as List<dynamic>;
        _memTranslations[code] = decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {}
  }
  static const List<Map<String, dynamic>> supportedLanguages = [
    {'code': 'id', 'name': 'Indonesian', 'native': 'Bahasa Indonesia', 'quranComId': 33, 'edition': 'Kemenag RI'},
    {'code': 'en', 'name': 'English', 'native': 'English', 'quranComId': 20, 'edition': 'Saheeh International'},
    {'code': 'ar', 'name': 'Arabic', 'native': 'العربية', 'quranComId': 16, 'edition': 'التفسير الميسر'},
    {'code': 'ms', 'name': 'Malay', 'native': 'Bahasa Melayu', 'quranComId': 39, 'edition': 'Abdullah Basmeih'},
    {'code': 'tr', 'name': 'Turkish', 'native': 'Türkçe', 'quranComId': 77, 'edition': 'Diyanet İşleri'},
    {'code': 'ur', 'name': 'Urdu', 'native': 'اردو', 'quranComId': 97, 'edition': 'فتح محمد جالندھری'},
    {'code': 'ja', 'name': 'Japanese', 'native': '日本語', 'quranComId': 35, 'edition': 'Ryoichi Mita'},
    {'code': 'ko', 'name': 'Korean', 'native': '한국어', 'quranComId': 36, 'edition': 'Korean Translation'},
    {'code': 'zh', 'name': 'Chinese', 'native': '中文', 'quranComId': 56, 'edition': 'Ma Jian (马坚)'},
    {'code': 'fr', 'name': 'French', 'native': 'Français', 'quranComId': 31, 'edition': 'Muhammad Hamidullah'},
    {'code': 'es', 'name': 'Spanish', 'native': 'Español', 'quranComId': 83, 'edition': 'Isa Garcia'},
    {'code': 'de', 'name': 'German', 'native': 'Deutsch', 'quranComId': 27, 'edition': 'Frank Bubenheim'},
    {'code': 'ru', 'name': 'Russian', 'native': 'Русский', 'quranComId': 45, 'edition': 'Elmir Kuliev'},
    {'code': 'bn', 'name': 'Bengali', 'native': 'বাংলা', 'quranComId': 161, 'edition': 'Taisirul Quran'},
    {'code': 'hi', 'name': 'Hindi', 'native': 'हिन्दी', 'quranComId': 122, 'edition': 'Azizul Haq'},
    {'code': 'nl', 'name': 'Dutch', 'native': 'Nederlands', 'quranComId': 144, 'edition': 'Sofian Siregar'},
    {'code': 'it', 'name': 'Italian', 'native': 'Italiano', 'quranComId': 153, 'edition': 'Hamza Piccardo'},
    {'code': 'pt', 'name': 'Portuguese', 'native': 'Português', 'quranComId': 43, 'edition': 'Samir El-Hayek'},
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
    final savedTrans = prefs.getString('translation_lang_code') ?? saved;
    await _ensureMemTranslationLoaded(savedTrans);
    translationLang.value = savedTrans;
    isAdFree.value = prefs.getBool('is_gold_supporter') ?? false;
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

    await _ensureMemTranslationLoaded(code);
    final alreadyDownloaded = (prefs.getBool('trans_downloaded_$code') ?? false) && _memTranslations.containsKey(code);
    if (!alreadyDownloaded) {
      final info = supportedLanguages.firstWhere((e) => e['code'] == code, orElse: () => supportedLanguages[1]);
      final qId = info['quranComId'] as int;
      onStatus?.call('Downloading ${info['native']}...');
      final dot = String.fromCharCode(46);
      final host = 'api' + dot + 'quran' + dot + 'com';
      final uri = Uri.parse('https://$host/api/v4/quran/translations/$qId');
      final resp = await http.get(uri, headers: {'User-Agent': 'QuranDigitalApp/1.0'}).timeout(const Duration(seconds: 35));
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}');
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final list = data['translations'] as List<dynamic>? ?? [];
      final cleanedList = list
          .map((item) => (item['text'] ?? '').toString().replaceAll(RegExp(r'<[^>]*>'), '').trim())
          .toList();

      _memTranslations[code] = cleanedList;
      try {
        final dir = await getApplicationDocumentsDirectory();
        final file = File('${dir.path}/trans_cache_$code.json');
        await file.writeAsString(jsonEncode(cleanedList), flush: true);
      } catch (_) {}

      final db = await DatabaseHelper.instance.database;
      try {
        await db.execute('ALTER TABLE verses ADD COLUMN trans_$code TEXT');
      } catch (_) {}
      final rows = await db.rawQuery('SELECT id FROM verses ORDER BY id ASC');
      final batch = db.batch();
      for (int i = 0; i < cleanedList.length && i < rows.length; i++) {
        batch.rawUpdate('UPDATE verses SET trans_$code = ? WHERE id = ?', [cleanedList[i], rows[i]['id']]);
      }
      await batch.commit(noResult: true);
      try {
        await db.rawQuery('SELECT trans_$code FROM verses LIMIT 1');
      } catch (_) {}
      await prefs.setBool('trans_downloaded_$code', true);
    }

    await prefs.setString('translation_lang_code', code);
    translationLang.value = code;
  }
  static bool get isRtl => currentCode.value == 'ar' || currentCode.value == 'ur';

  static String t(String key) {
    if (key == 'app_title') return 'Quran Pintar';
    final lang = currentCode.value;
    return _dict[lang]?[key] ?? _dict['en']?[key] ?? _dict['id']?[key] ?? key;
  }
  static const Map<String, Map<String, String>> _dict = {
    'id': {
      'app_title': 'Quran Pintar', 'tab_quran': "Al-Qur'an", 'tab_prayer': 'Shalat', 'tab_playlist': 'Playlist', 'tab_qibla': 'Arah Kiblat', 'tab_bookmark': 'Bookmark',
      'last_read': 'Terakhir Baca', 'continue_read': 'Lanjutkan', 'search_hint': 'Filter cepat surat (mis. Kahfi, 18)...',
      'surah': 'Surah', 'juz': 'Juz', 'page': 'Halaman', 'verses': 'Ayat', 'next_prayer': 'Berikutnya', 'city': 'Kota',
      'test_adhan': 'Tes Adzan', 'test_notif': 'Tes Notifikasi', 'stop': 'Stop', 'ongoing': 'Sekarang', 'passed': 'Sudah lewat',
      'ago': 'lalu', 'left': 'lagi', 'hour_short': 'jam', 'min_short': 'mnt',
      'p_imsak': 'Imsak', 'p_subuh': 'Subuh', 'p_terbit': 'Terbit', 'p_dzuhur': 'Dzuhur', 'p_ashar': 'Ashar', 'p_maghrib': 'Maghrib', 'p_isya': 'Isya',
      'mode_adzan': 'Adzan', 'mode_alarm': 'Alarm', 'mode_silent': 'Hening', 'mode_off': 'Mati',
      'qibla_header': 'Kompas Penunjuk Kiblat', 'qibla_angle': 'Sudut Kiblat', 'device_heading': 'Arah HP', 'kaaba_dist': "Jarak Ka'bah",
      'qibla_tip': 'Jauhkan HP dari benda logam atau magnetik agar jarum kompas tetap akurat.',
      'playlist_sub': 'Murottal & Hafalan Pilihan', 'playlist_title': "Playlist Audio Al-Qur'an", 'playlist_desc': 'Putar berulang atau buat daftar putar sendiri', 'create_btn': '+ Buat',
      'pl_1_t': "Ayat Perlindungan & Ruqyah Syar'iyyah", 'pl_1_s': '6 bacaan • Al-Fatihah, Ayat Kursi, 3 Qul',
      'pl_2_t': "Sunnah Malam Jum'at & Sebelum Tidur", 'pl_2_s': '2 bacaan • Al-Kahf (1-10) & Al-Mulk (Full)',
      'pl_3_t': 'Pembuka Rezeki & Keberkahan Pagi', 'pl_3_s': "2 bacaan • Al-Waqi'ah & Ar-Rahman (Full)",
      'pl_4_t': "Hafalan Juz 'Amma (Surat Pendek)", 'pl_4_s': '6 bacaan • Ad-Dhuha s/d Al-Kautsar',
      'reading_settings': 'Pengaturan Baca & Audio', 'arabic_size': 'Ukuran Huruf Arab', 'rasm_type': 'Jenis Penulisan (Rasm)', 'reciter': 'Qari Murattal',
      'tajwid_color': 'Tajwid Berwarna', 'tajwid_guide': 'Pengaturan & Panduan Hukum Tajwid', 'show_latin': 'Tampilkan Teks Latin', 'show_translation': 'Tampilkan Terjemahan',
      'app_language': 'Bahasa Aplikasi', 'close': 'Tutup', 'cancel': 'Batal', 'exit_title': 'Keluar dari Aplikasi?', 'exit_body': 'Apakah Anda yakin ingin keluar dari Quran Pintar?', 'exit_btn': 'Keluar',
      'search_title': "Pencarian Al-Qur'an", 'search_by': 'Cari berdasarkan:', 'cat_all': 'Semua', 'cat_surah': 'Surah & Ayat', 'cat_trans': 'Terjemahan', 'cat_latin': 'Bacaan Latin', 'cat_arab': 'Teks Arab',
      'search_empty': 'Pilih kategori pencarian di atas, lalu ketik kata kunci yang ingin Anda cari.',
      'info_title': 'Info & Panduan Aplikasi',
      'info_2_t': 'Panduan Praktis Penggunaan', 'info_2_b': '1. Interaksi Ayat: Ketuk ayat untuk menyetel Terakhir Baca, menyimpan Bookmark, atau memutar murattal mulai ayat tersebut.\n2. Mode Mushaf & Terjemahan: Ketuk ikon buku di atas surah untuk beralih antara tampilan Mushaf penuh dan tampilan per ayat.\n3. Tema, Font & 18 Bahasa: Ketuk ikon pengaturan di pojok kanan atas untuk mengubah warna tema, ukuran huruf Arab, jenis tulisan (IndoPak / Kemenag LPMQ), serta memilih 18 bahasa aplikasi dan terjemahan.\n4. Tajwid Berwarna & Panduan: Aktifkan Tajwid Berwarna lengkap dengan panduan hukum bacaan dan contoh audionya.\n5. Unduh Offline & Ganti Qari: Tekan ikon unduh di samping nama surah untuk mendengar tanpa internet, serta pilih Qari favorit Anda.\n6. Atur Pengulangan & Tempo: Ketuk ikon gerigi di bilah pemutar bawah untuk mengatur rentang ayat (Dari–Sampai), pengulangan, dan kecepatan suara secara langsung.\n7. Pencarian Cepat: Gunakan ikon pencarian untuk menemukan surah, nomor ayat, potongan teks Arab, bacaan Latin, atau terjemahan.\n8. Playlist Murattal & Hafalan: Putar rangkaian surah pilihan atau buat daftar putar pribadi di tab Playlist.\n9. Khatam & Bookmark: Pantau progres khatam harian dan kelola ayat tersimpan di tab Bookmark.\n10. Jadwal Shalat, Adzan, Kiblat & Widget: Atur mode Adzan/Alarm/Hening, pasang Widget Jadwal Shalat lewat tombol + Widget di tab Shalat, serta cek arah kiblat.',
      'info_3_t': 'Sumber Data Terverifikasi', 'info_3_b': '1. Teks Al-Qur\'an & Kaidah Tajwid: Mushaf Standar Indonesia (LPMQ Kemenag RI) & Quran.com.\n2. Terjemahan: Kementerian Agama RI & Edisi Internasional Resmi.\n3. Audio Murattal: EveryAyah Project.\n4. Jadwal Shalat & Arah Kiblat: Metode Hisab Kemenag RI.',
      'sup_title': 'Apresiasi & Pengembangan Aplikasi', 'sup_desc': 'Aplikasi ini dibangun agar tetap ringan dan nyaman digunakan. Apresiasi sukarela Anda membantu pemeliharaan sistem dan meningkatkan tingkatan Kartu Pendukung Anda.',
      'sup_adfree_title': 'Dukungan & Kartu Pendukung', 'sup_adfree_desc': 'Pilih nominal apresiasi sesuai keinginan Anda untuk membuka dan meningkatkan tingkatan Kartu Pendukung Anda.',
      'sup_t1': 'Dukungan Awal', 'sup_t2': 'Dukungan Penuh', 'sup_t3': 'Mitra Pengembang', 'sup_again': 'Kirim Apresiasi Lagi',
      'sup_gold_msg': 'Terima kasih telah menjadi bagian dari perjalanan pengembangan aplikasi ini. Status Kartu Pendukung Anda aktif permanen.',

      'corr_title': 'Koreksi Penulisan & Kontak', 'corr_desc': 'Jika menemukan kesalahan penulisan ayat, terjemahan, atau masukan pengembangan aplikasi, silakan hubungi email resmi kami:',
      'notif_title': 'Waktu Shalat', 'notif_body': 'Mari tunaikan shalat tepat waktu.',
      'next_surah_btn': 'Lanjutkan ke Surah Berikutnya', 'jump_to': 'Pergi ke', 'speed': 'Kecepatan', 'repeat': 'Ulang', 'limit': 'Batas',
    },
    'en': {
      'app_title': 'Quran Pintar', 'tab_quran': 'Quran', 'tab_prayer': 'Prayer', 'tab_playlist': 'Playlist', 'tab_qibla': 'Qibla', 'tab_bookmark': 'Bookmarks',
      'last_read': 'Last Read', 'continue_read': 'Continue', 'search_hint': 'Quick filter surah (e.g. Kahf, 18)...',
      'surah': 'Surah', 'juz': 'Juz', 'page': 'Page', 'verses': 'Verses', 'next_prayer': 'Next', 'city': 'City',
      'test_adhan': 'Test Adhan', 'test_notif': 'Test Alert', 'stop': 'Stop', 'ongoing': 'Now', 'passed': 'Passed',
      'ago': 'ago', 'left': 'left', 'hour_short': 'hr', 'min_short': 'min',
      'p_imsak': 'Imsak', 'p_subuh': 'Fajr', 'p_terbit': 'Sunrise', 'p_dzuhur': 'Dhuhr', 'p_ashar': 'Asr', 'p_maghrib': 'Maghrib', 'p_isya': 'Isha',
      'mode_adzan': 'Adhan', 'mode_alarm': 'Alarm', 'mode_silent': 'Silent', 'mode_off': 'Off',
      'qibla_header': 'Qibla Direction Compass', 'qibla_angle': 'Qibla Angle', 'device_heading': 'Heading', 'kaaba_dist': 'To Kaaba',
      'qibla_tip': 'Keep your phone away from metal or magnetic objects for accurate compass reading.',
      'playlist_sub': 'Selected Recitations & Memorization', 'playlist_title': 'Quran Audio Playlists', 'playlist_desc': 'Repeat playback or create your own playlist', 'create_btn': '+ Create',
      'pl_1_t': 'Protection & Ruqyah Verses', 'pl_1_s': '6 items • Al-Fatihah, Ayat Kursi, 3 Quls',
      'pl_2_t': 'Friday Night & Bedtime Sunnah', 'pl_2_s': '2 items • Al-Kahf (1-10) & Al-Mulk (Full)',
      'pl_3_t': 'Morning Blessings & Sustenance', 'pl_3_s': "2 items • Al-Waqi'ah & Ar-Rahman (Full)",
      'pl_4_t': "Juz 'Amma Memorization (Short Surahs)", 'pl_4_s': '6 items • Ad-Dhuha to Al-Kautsar',
      'reading_settings': 'Reading & Audio Settings', 'arabic_size': 'Arabic Font Size', 'rasm_type': 'Script Type (Rasm)', 'reciter': 'Reciter (Qari)',
      'tajwid_color': 'Color Coded Tajweed', 'tajwid_guide': 'Tajweed Rules & Color Guide', 'show_latin': 'Show Transliteration', 'show_translation': 'Show Translation',
      'app_language': 'App Language', 'close': 'Close', 'cancel': 'Cancel', 'exit_title': 'Exit Application?', 'exit_body': 'Are you sure you want to exit Quran Pintar?', 'exit_btn': 'Exit',
      'search_title': 'Search Quran', 'search_by': 'Search by:', 'cat_all': 'All', 'cat_surah': 'Surah & Verse', 'cat_trans': 'Translation', 'cat_latin': 'Transliteration', 'cat_arab': 'Arabic Text',
      'search_empty': 'Select a search category above and enter your keyword.',
      'info_title': 'App Info & Guide',
      'info_2_t': 'Quick User Guide', 'info_2_b': '1. Verse Actions: Tap any verse to set Last Read, save a Bookmark, or start audio playback from that verse.\n2. Mushaf & Translation Modes: Tap the book icon at the top to switch between full Mushaf view and verse-by-verse view.\n3. Themes, Fonts & 18 Languages: Tap the top-right settings icon to customize app theme colors, Arabic font size, script style (IndoPak / Kemenag LPMQ), and 18 app/translation languages.\n4. Color-Coded Tajweed: Enable Tajweed highlights along with the interactive Tajweed rules and audio examples.\n5. Offline Audio & Qari Selection: Tap the download icon beside any Surah for offline listening and switch Qari anytime.\n6. Repeat Range & Speed: Tap the gear icon on the bottom player bar to set verse ranges, repeat counts, and live playback speed.\n7. Quick Search: Search by Surah, verse number, Arabic text, transliteration, or translation keywords.\n8. Audio & Memorization Playlists: Play curated playlists or build your own custom list in the Playlist tab.\n9. Khatam & Bookmarks: Track your daily Khatam progress and manage saved verses in the Bookmarks tab.\n10. Prayer Times, Adhan, Qibla & Widget: Configure Adhan/Alarm/Silent alerts, pin the home screen widget via + Widget in the Prayer tab, and check Qibla direction.',
      'info_3_t': 'Verified Data Sources', 'info_3_b': '1. Quran Text & Tajweed Rules: Indonesian Standard Mushaf (LPMQ Ministry of Religious Affairs) & Quran.com.\n2. Translations: Kemenag RI & Official International Editions.\n3. Audio Recitation: EveryAyah Project.\n4. Prayer Times & Qibla: Kemenag RI Astronomical Calculation.',
      'sup_title': 'App Appreciation & Development', 'sup_desc': 'Built to stay lightweight, comfortable, and ad-free. Your voluntary appreciation supports system maintenance and unlocks the Gold Card.',
      'sup_adfree_title': 'Enable Ad-Free Forever', 'sup_adfree_desc': 'Choose any appreciation tier you prefer to unlock the Gold Card and remove all ads permanently.',
      'sup_t1': 'Starter', 'sup_t2': 'Full Support', 'sup_t3': 'Developer Partner', 'sup_again': 'Send Appreciation Again',
      'sup_gold_msg': 'Thank you for being part of our development journey. Your Gold Card status is permanently active.',
      'corr_title': 'Text Correction & Contact', 'corr_desc': 'If you find any typo in Quranic text, translation, or have feedback, please contact our official email:',
      'notif_title': 'Prayer Time', 'notif_body': 'It is time to perform your prayer.',
      'next_surah_btn': 'Continue to Next Surah', 'jump_to': 'Go to', 'speed': 'Speed', 'repeat': 'Repeat', 'limit': 'Stop Limit',
    },
    'ar': {
      'app_title': 'القرآن الكريم', 'tab_quran': 'القرآن', 'tab_prayer': 'الصلاة', 'tab_playlist': 'القوائم', 'tab_qibla': 'القبلة', 'tab_bookmark': 'المحفوظات',
      'last_read': 'آخر قراءة', 'continue_read': 'متابعة', 'search_hint': 'ابحث عن سورة أو رقم...',
      'surah': 'سورة', 'juz': 'جزء', 'page': 'صفحة', 'verses': 'آيات', 'next_prayer': 'التالي', 'city': 'المدينة',
      'test_adhan': 'تجربة الأذان', 'test_notif': 'تجربة التنبيه', 'stop': 'إيقاف', 'ongoing': 'الآن', 'passed': 'انتهى',
      'ago': 'مضت', 'left': 'متبقي', 'hour_short': 'س', 'min_short': 'د',
      'p_imsak': 'الإمساك', 'p_subuh': 'الفجر', 'p_terbit': 'الشروق', 'p_dzuhur': 'الظهر', 'p_ashar': 'العصر', 'p_maghrib': 'المغرب', 'p_isya': 'العشاء',
      'mode_adzan': 'أذان', 'mode_alarm': 'منبه', 'mode_silent': 'صامت', 'mode_off': 'إيقاف',
      'qibla_header': 'بوصلة اتجاه القبلة', 'qibla_angle': 'زاوية القبلة', 'device_heading': 'اتجاه الهاتف', 'kaaba_dist': 'المسافة للكعبة',
      'qibla_tip': 'أبعد الهاتف عن المعادن والمغناطيس لضمان دقة البوصلة.',
      'playlist_sub': 'تلاوات مختارة وحفظ', 'playlist_title': 'قوائم تشغيل القرآن', 'playlist_desc': 'تكرار التلاوة أو إنشاء قائمة خاصة بك', 'create_btn': '+ إنشاء',
      'pl_1_t': 'آيات الحفظ والرقية الشرعية', 'pl_1_s': '٦ مقاطع • الفاتحة، آية الكرسي، المعوذات',
      'pl_2_t': 'سنن ليلة الجمعة وقبل النوم', 'pl_2_s': 'مقطعان • الكهف (١-١٠) والملك كاملة',
      'pl_3_t': 'أذكار الصباح وسعة الرزق', 'pl_3_s': 'مقطعان • الواقعة والرحمن كاملة',
      'pl_4_t': 'حفظ جزء عمّ (قصار السور)', 'pl_4_s': '٦ مقاطع • من الضحى إلى الكوثر',
      'reading_settings': 'إعدادات القراءة والصوت', 'arabic_size': 'حجم الخط العربي', 'rasm_type': 'نوع الرسم', 'reciter': 'القارئ',
      'tajwid_color': 'أحكام التجويد الملونة', 'tajwid_guide': 'دليل وألوان التجويد', 'show_latin': 'إظهار النطق اللاتيني', 'show_translation': 'إظهار التفسير / الترجمة',
      'app_language': 'لغة التطبيق', 'close': 'إغلاق', 'cancel': 'إلغاء', 'exit_title': 'الخروج من التطبيق؟', 'exit_body': 'هل أنت متأكد أنك تريد الخروج من التطبيق؟', 'exit_btn': 'خروج',
      'search_title': 'البحث في القرآن', 'search_by': 'البحث حسب:', 'cat_all': 'الكل', 'cat_surah': 'السورة والآية', 'cat_trans': 'التفسير', 'cat_latin': 'النطق اللاتيني', 'cat_arab': 'النص العربي',
      'search_empty': 'اختر فئة البحث أعلاه ثم اكتب الكلمة المطلوبة.',
      'info_title': 'معلومات ودليل التطبيق',
      'info_2_t': 'دليل الاستخدام السريع', 'info_2_b': '• اضغط على أي آية لحفظها أو تشغيل التلاوة.\n• اضغط على أيقونة التحميل بجانب اسم السورة للاستماع بدون إنترنت.',
      'info_3_t': 'مصادر البيانات المعتمدة', 'info_3_b': '• نص القرآن والتجويد: Quran.com و Tanzil.\n• التفسير الميسر والتلاوات الصوتية المعتمدة.',
      'sup_title': 'تقدير وتطوير التطبيق', 'sup_desc': 'صُمم هذا التطبيق ليبقى خفيفاً ومريحاً وخالياً من الإعلانات. تقديرك الطوعي يساهم في صيانة النظام وتفعيل البطاقة الذهبية.',
      'sup_adfree_title': 'تفعيل وضع بدون إعلانات للأبد', 'sup_adfree_desc': 'اختر أي قيمة تقدير تناسبك لتفعيل البطاقة الذهبية وإزالة جميع الإعلانات نهائياً.',
      'sup_t1': 'تقدير أولي', 'sup_t2': 'دعم كامل', 'sup_t3': 'شريك التطوير', 'sup_again': 'إرسال تقدير مرة أخرى',
      'sup_gold_msg': 'شكراً لكونك جزءاً من مسيرة تطوير هذا التطبيق. البطاقة الذهبية مفعلة لديك بشكل دائم.',
      'corr_title': 'تصحيح الكتابة والتواصل', 'corr_desc': 'إذا لاحظت أي خطأ في كتابة الآيات أو التفسير أو لديك اقتراح، يرجى مراسلتنا عبر البريد الرسمي:',
      'notif_title': 'وقت الصلاة', 'notif_body': 'حان الآن موعد الصلاة.',
      'next_surah_btn': 'الانتقال إلى السورة التالية', 'jump_to': 'الانتقال إلى', 'speed': 'السرعة', 'repeat': 'التكرار', 'limit': 'التوقف',
    },
    'ms': {
      'app_title': 'Al-Quran Digital', 'tab_quran': 'Al-Quran', 'tab_prayer': 'Solat', 'tab_playlist': 'Senarai', 'tab_qibla': 'Arah Kiblat', 'tab_bookmark': 'Penanda',
      'last_read': 'Bacaan Terakhir', 'continue_read': 'Sambung', 'search_hint': 'Tapis pantas surah (cth. Kahfi, 18)...',
      'surah': 'Surah', 'juz': 'Juzuk', 'page': 'Muka Surat', 'verses': 'Ayat', 'next_prayer': 'Seterusnya', 'city': 'Bandar',
      'test_adhan': 'Uji Azan', 'test_notif': 'Uji Notifikasi', 'stop': 'Henti', 'ongoing': 'Sekarang', 'passed': 'Telah berlalu',
      'ago': 'lalu', 'left': 'lagi', 'hour_short': 'jam', 'min_short': 'min',
      'p_imsak': 'Imsak', 'p_subuh': 'Subuh', 'p_terbit': 'Syuruk', 'p_dzuhur': 'Zohor', 'p_ashar': 'Asar', 'p_maghrib': 'Maghrib', 'p_isya': 'Isyak',
      'mode_adzan': 'Azan', 'mode_alarm': 'Penggera', 'mode_silent': 'Senyap', 'mode_off': 'Mati',
      'qibla_header': 'Kompas Arah Kiblat', 'qibla_angle': 'Sudut Kiblat', 'device_heading': 'Arah Telefon', 'kaaba_dist': 'Jarak Kaabah',
      'qibla_tip': 'Jauhkan telefon daripada logam atau magnet agar kompas kekal tepat.',
      'playlist_sub': 'Bacaan & Hafazan Pilihan', 'playlist_title': 'Senarai Main Audio Al-Quran', 'playlist_desc': 'Main berulang atau bina senarai main sendiri', 'create_btn': '+ Bina',
      'pl_1_t': "Ayat Perlindungan & Ruqyah Syar'iyyah", 'pl_1_s': '6 bacaan • Al-Fatihah, Ayat Kursi, 3 Qul',
      'pl_2_t': 'Sunnah Malam Jumaat & Sebelum Tidur', 'pl_2_s': '2 bacaan • Al-Kahf (1-10) & Al-Mulk (Penuh)',
      'pl_3_t': 'Pembuka Rezeki & Keberkatan Pagi', 'pl_3_s': "2 bacaan • Al-Waqi'ah & Ar-Rahman (Penuh)",
      'pl_4_t': "Hafalan Juz 'Amma (Surah Pendek)", 'pl_4_s': '6 bacaan • Ad-Dhuha hingga Al-Kautsar',
      'reading_settings': 'Tetapan Bacaan & Audio', 'arabic_size': 'Saiz Tulisan Arab', 'rasm_type': 'Jenis Penulisan (Rasm)', 'reciter': 'Qari Bacaan',
      'tajwid_color': 'Tajwid Berwarna', 'tajwid_guide': 'Panduan Hukum Tajwid', 'show_latin': 'Papar Teks Rumi', 'show_translation': 'Papar Terjemahan',
      'app_language': 'Bahasa Aplikasi', 'close': 'Tutup', 'cancel': 'Batal', 'exit_title': 'Keluar dari Aplikasi?', 'exit_body': 'Adakah anda pasti mahu keluar daripada Quran Pintar?', 'exit_btn': 'Keluar',
      'search_title': 'Carian Al-Quran', 'search_by': 'Cari berdasarkan:', 'cat_all': 'Semua', 'cat_surah': 'Surah & Ayat', 'cat_trans': 'Terjemahan', 'cat_latin': 'Teks Rumi', 'cat_arab': 'Teks Arab',
      'search_empty': 'Pilih kategori carian di atas dan taip kata kunci anda.',
      'info_title': 'Info & Panduan Aplikasi',
      'info_2_t': 'Panduan Pantas Penggunaan', 'info_2_b': '• Ketik ayat untuk Penanda atau Main Audio.\n• Tekan ikon muat turun di sebelah nama surah untuk mendengar luar talian.',
      'info_3_t': 'Sumber Data Sahih', 'info_3_b': '• Teks & Tajwid: Quran.com & Tanzil.\n• Terjemahan: Tafsir Pimpinan Ar-Rahman & Edisi Rasmi.',
      'sup_title': 'Penghargaan & Pembangunan Aplikasi', 'sup_desc': 'Aplikasi ini dibina agar kekal ringan, selesa, dan bebas iklan. Penghargaan sukarela anda membantu penyelenggaraan sistem dan mengaktifkan Kad Emas.',
      'sup_adfree_title': 'Aktifkan Bebas Iklan Selamanya', 'sup_adfree_desc': 'Pilih mana-mana nilai penghargaan mengikut keinginan anda untuk mengaktifkan Kad Emas dan membuang semua iklan selamanya.',
      'sup_t1': 'Sokongan Awal', 'sup_t2': 'Sokongan Penuh', 'sup_t3': 'Rakan Pembangun', 'sup_again': 'Hantar Penghargaan Lagi',
      'sup_gold_msg': 'Terima kasih kerana menjadi sebahagian daripada perjalanan pembangunan aplikasi ini. Status Kad Emas anda aktif secara kekal.',
      'corr_title': 'Pembetulan Penulisan & Hubungi', 'corr_desc': 'Jika terdapat kesilapan penulisan ayat, terjemahan, atau cadangan, sila hubungi e-mel rasmi kami:',
      'notif_title': 'Waktu Solat', 'notif_body': 'Telah masuk waktu solat.',
      'next_surah_btn': 'Teruskan ke Surah Seterusnya', 'jump_to': 'Pergi ke', 'speed': 'Kelajuan', 'repeat': 'Ulang', 'limit': 'Had',
    },
    'tr': {
      'app_title': "Dijital Kur'an", 'tab_quran': "Kur'an", 'tab_prayer': 'Namaz', 'tab_playlist': 'Liste', 'tab_qibla': 'Kıble', 'tab_bookmark': 'Yer İmleri',
      'last_read': 'Son Okunan', 'continue_read': 'Devam Et', 'search_hint': 'Sure ara (örn. Kehf, 18)...',
      'surah': 'Sure', 'juz': 'Cüz', 'page': 'Sayfa', 'verses': 'Ayet', 'next_prayer': 'Sonraki', 'city': 'Şehir',
      'test_adhan': 'Ezanı Dene', 'test_notif': 'Bildirimi Dene', 'stop': 'Durdur', 'ongoing': 'Şimdi', 'passed': 'Vakit geçti',
      'ago': 'önce', 'left': 'kaldı', 'hour_short': 'sa', 'min_short': 'dk',
      'p_imsak': 'İmsak', 'p_subuh': 'Sabah', 'p_terbit': 'Güneş', 'p_dzuhur': 'Öğle', 'p_ashar': 'İkindi', 'p_maghrib': 'Akşam', 'p_isya': 'Yatsı',
      'mode_adzan': 'Ezan', 'mode_alarm': 'Alarm', 'mode_silent': 'Sessiz', 'mode_off': 'Kapalı',
      'qibla_header': 'Kıble Yönü Pusulası', 'qibla_angle': 'Kıble Açısı', 'device_heading': 'Cihaz Yönü', 'kaaba_dist': 'Kabe Uzaklığı',
      'qibla_tip': 'Doğru pusula ölçümü için telefonu metal ve mıknatıslardan uzak tutun.',
      'playlist_sub': 'Seçilmiş Tilavet ve Ezberler', 'playlist_title': "Kur'an Ses Listeleri", 'playlist_desc': 'Tekrarlı dinleyin veya kendi listenizi oluşturun', 'create_btn': '+ Oluştur',
      'pl_1_t': 'Korunma ve Rukye Ayetleri', 'pl_1_s': '6 bölüm • Fatiha, Ayetel Kürsi, 3 Kul',
      'pl_2_t': 'Cuma Gecesi ve Uyku Öncesi Sünneti', 'pl_2_s': '2 bölüm • Kehf (1-10) ve Mülk (Tam)',
      'pl_3_t': 'Sabah Bereketi ve Rızık Sureleri', 'pl_3_s': '2 bölüm • Vakıa ve Rahman (Tam)',
      'pl_4_t': 'Amme Cüzü Ezberi (Kısa Sureler)', 'pl_4_s': '6 bölüm • Duha - Kevser arası',
      'reading_settings': 'Okuma ve Ses Ayarları', 'arabic_size': 'Arapça Yazı Boyutu', 'rasm_type': 'Yazım Türü (Rasm)', 'reciter': 'Kari (Hafız)',
      'tajwid_color': 'Renkli Tecvid', 'tajwid_guide': 'Tecvid Kuralları Rehberi', 'show_latin': 'Latince Okunuşu Göster', 'show_translation': 'Meali Göster',
      'app_language': 'Uygulama Dili', 'close': 'Kapat', 'cancel': 'İptal', 'exit_title': 'Uygulamadan Çıkılsın mı?', 'exit_body': "Dijital Kur'an uygulamasından çıkmak istediğinize emin misiniz?", 'exit_btn': 'Çıkış',
      'search_title': "Kur'an Arama", 'search_by': 'Arama türü:', 'cat_all': 'Tümü', 'cat_surah': 'Sure ve Ayet', 'cat_trans': 'Meal', 'cat_latin': 'Latince Okunuş', 'cat_arab': 'Arapça Metin',
      'search_empty': 'Yukarıdan bir arama kategorisi seçin ve anahtar kelimeyi yazın.',
      'info_title': 'Uygulama Bilgisi ve Rehber',
      'info_2_t': 'Hızlı Kullanım Rehberi', 'info_2_b': '• Yer imi veya sesli dinleme için herhangi bir ayete dokunun.\n• Çevrimdışı dinlemek için sure yanındaki indirme simgesine dokunun.',
      'info_3_t': 'Doğrulanmış Veri Kaynakları', 'info_3_b': '• Metin ve Tecvid: Quran.com & Tanzil.\n• Meal: Diyanet İşleri Başkanlığı & Resmi Mealler.',
      'sup_title': 'Uygulama Takdiri ve Geliştirme', 'sup_desc': 'Bu uygulama hafif, rahat ve reklamsız kalacak şekilde geliştirilmiştir. Gönüllü takdiriniz sistem bakımına katkı sağlar ve Altın Kartı etkinleştirir.',
      'sup_adfree_title': 'Sonsuza Kadar Reklamsız Kullanım', 'sup_adfree_desc': 'Altın Kartı etkinleştirmek ve tüm reklamları kalıcı olarak kaldırmak için dilediğiniz takdir seçeneğini seçin.',
      'sup_t1': 'Başlangıç', 'sup_t2': 'Tam Destek', 'sup_t3': 'Geliştirici Ortağı', 'sup_again': 'Tekrar Takdir Gönder',
      'sup_gold_msg': 'Geliştirme yolculuğumuzun bir parçası olduğunuz için teşekkür ederiz. Altın Kart statünüz kalıcı olarak aktiftir.',
      'corr_title': 'Yazım Düzeltme ve İletişim', 'corr_desc': 'Ayetlerde, mealde herhangi bir yazım hatası fark ederseniz veya öneriniz varsa resmi e-posta adresimizden bize ulaşın:',
      'notif_title': 'Namaz Vakti', 'notif_body': 'Namaz vakti girdi.',
      'next_surah_btn': 'Sonraki Sureye Geç', 'jump_to': 'Git', 'speed': 'Hız', 'repeat': 'Tekrar', 'limit': 'Sınır',
    },
    'ur': {
      'app_title': 'ڈیجیٹل قرآن', 'tab_quran': 'قرآن', 'tab_prayer': 'نماز', 'tab_playlist': 'پلے لسٹ', 'tab_qibla': 'قبلہ', 'tab_bookmark': 'بک مارکس',
      'last_read': 'آخری تلاوت', 'continue_read': 'جاری رکھیں', 'search_hint': 'سورت تلاش کریں...',
      'surah': 'سورت', 'juz': 'پارہ', 'page': 'صفحہ', 'verses': 'آیات', 'next_prayer': 'اگلی نماز', 'city': 'شہر',
      'test_adhan': 'اذان ٹیسٹ', 'test_notif': 'اطلاع ٹیسٹ', 'stop': 'روکیں', 'ongoing': 'ابھی', 'passed': 'وقت گزر گیا',
      'ago': 'پہلے', 'left': 'باقی', 'hour_short': 'گھنٹہ', 'min_short': 'منٹ',
      'p_imsak': 'سحری', 'p_subuh': 'فجر', 'p_terbit': 'طلوع', 'p_dzuhur': 'ظہر', 'p_ashar': 'عصر', 'p_maghrib': 'مغرب', 'p_isya': 'عشاء',
      'mode_adzan': 'اذان', 'mode_alarm': 'الارم', 'mode_silent': 'خاموش', 'mode_off': 'بند',
      'qibla_header': 'قبلہ رخ قطب نما', 'qibla_angle': 'زاویہ قبلہ', 'device_heading': 'فون کا رخ', 'kaaba_dist': 'کعبہ کا فاصلہ',
      'qibla_tip': 'درست سمت کے لیے فون کو دھات اور مقناطیس سے دور رکھیں۔',
      'playlist_sub': 'منتخب تلاوت اور حفظ', 'playlist_title': 'قرآن آڈیو پلے لسٹس', 'playlist_desc': 'بار بار سنیں یا اپنی پلے لسٹ بنائیں', 'create_btn': '+ بنائیں',
      'pl_1_t': 'حفاظت اور رقیہ شرعیہ کی آیات', 'pl_1_s': '6 حصے • الفاتحہ، آیۃ الکرسی، معوذات',
      'pl_2_t': 'شب جمعہ اور سونے سے پہلے کی سنتیں', 'pl_2_s': '2 حصے • الکہف (1-10) اور الملک مکمل',
      'pl_3_t': 'صبح کی برکت اور رزق کی سورتیں', 'pl_3_s': '2 حصے • الواقعہ اور الرحمن مکمل',
      'pl_4_t': 'پارہ عمّ حفظ (چھوٹی سورتیں)', 'pl_4_s': '6 حصے • الضحیٰ تا الکوثر',
      'reading_settings': 'تلاوت اور آڈیو ترتیبات', 'arabic_size': 'عربی خط کا سائز', 'rasm_type': 'رسم الخط', 'reciter': 'قاری',
      'tajwid_color': 'رنگین تجوید', 'tajwid_guide': 'تجوید کے قواعد', 'show_latin': 'رومن تلفظ دکھائیں', 'show_translation': 'ترجمہ دکھائیں',
      'app_language': 'ایپ کی زبان', 'close': 'بند کریں', 'cancel': 'منسوخ', 'exit_title': 'ایپ بند کریں؟', 'exit_body': 'کیا آپ واقعی ایپ بند کرنا چاہتے ہیں؟', 'exit_btn': 'باہر نکلیں',
      'search_title': 'قرآن تلاش کریں', 'search_by': 'تلاش کی قسم:', 'cat_all': 'سب', 'cat_surah': 'سورت اور آیت', 'cat_trans': 'ترجمہ', 'cat_latin': 'رومن تلفظ', 'cat_arab': 'عربی متن',
      'search_empty': 'اوپر سے زمرہ منتخب کریں اور لفظ لکھیں۔',
      'info_title': 'ایپ کی معلومات اور رہنمائی',
      'info_2_t': 'فوری رہنمائی', 'info_2_b': '• بک مارک یا تلاوت سننے کے لیے کسی بھی آیت پر ٹیپ کریں۔\n• آف لائن سننے کے لیے ڈاؤن لوڈ آئیکن دبائیں۔',
      'info_3_t': 'مستند ڈیٹا ذرائع', 'info_3_b': '• متن و تجوید: Quran.com اور Tanzil۔\n• ترجمہ: مستند عالمی تراجم۔',
      'sup_title': 'ایپ کی قدردانی اور ترقی', 'sup_desc': 'یہ ایپ ہلکی، آرام دہ اور اشتہارات سے پاک رہنے کے لیے بنائی گئی ہے۔ آپ کی رضاکارانہ قدردانی نظام کی دیکھ بھال میں مدد دیتی ہے اور گولڈ کارڈ فعال کرتی ہے۔',
      'sup_adfree_title': 'ہمیشہ کے لیے اشتہارات سے پاک کریں', 'sup_adfree_desc': 'گولڈ کارڈ فعال کرنے اور تمام اشتہارات ہمیشہ کے لیے ختم کرنے کے لیے اپنی پسند کی قدردانی منتخب کریں۔',
      'sup_t1': 'ابتدائی تعاون', 'sup_t2': 'مکمل تعاون', 'sup_t3': 'ترقیاتی ساتھی', 'sup_again': 'دوبارہ قدردانی بھیجیں',
      'sup_gold_msg': 'ہماری ترقیاتی کاوش کا حصہ بننے کا شکریہ۔ آپ کا گولڈ کارڈ مستقل طور پر فعال ہے۔',
      'corr_title': 'تصحیحِ متن اور رابطہ', 'corr_desc': 'اگر آیات یا ترجمے میں کوئی کتابت کی غلطی نظر آئے یا کوئی تجویز ہو تو ہمارے سرکاری ای میل پر رابطہ کریں:',
      'notif_title': 'نماز کا وقت', 'notif_body': 'نماز کا وقت ہو گیا ہے۔',
      'next_surah_btn': 'اگلی سورت پر جائیں', 'jump_to': 'جائیں', 'speed': 'رفتار', 'repeat': 'دہرائیں', 'limit': 'حد',
    },
    'ja': {
      'app_title': 'デジタル・クルアーン', 'tab_quran': 'クルアーン', 'tab_prayer': '礼拝時間', 'tab_playlist': '再生リスト', 'tab_qibla': 'キブラ', 'tab_bookmark': 'しおり',
      'last_read': '前回の続き', 'continue_read': '続きを読む', 'search_hint': 'スーラ名や番号を検索...',
      'surah': 'スーラ', 'juz': 'ジュズ', 'page': 'ページ', 'verses': '節', 'next_prayer': '次の礼拝', 'city': '都市',
      'test_adhan': 'アザーン試聴', 'test_notif': '通知テスト', 'stop': '停止', 'ongoing': '現在', 'passed': '終了',
      'ago': '前', 'left': '後', 'hour_short': '時間', 'min_short': '分',
      'p_imsak': 'イムサーク', 'p_subuh': 'ファジュル', 'p_terbit': '日の出', 'p_dzuhur': 'ズフル', 'p_ashar': 'アスル', 'p_maghrib': 'マグリブ', 'p_isya': 'イシャー',
      'mode_adzan': 'アザーン', 'mode_alarm': 'アラーム', 'mode_silent': 'マナー', 'mode_off': 'オフ',
      'qibla_header': 'キブラ（礼拝方向）コンパス', 'qibla_angle': 'キブラ角度', 'device_heading': '端末の向き', 'kaaba_dist': 'カアバまでの距離',
      'qibla_tip': '正確な計測のため、金属や磁気から端末を離してください。',
      'playlist_sub': '厳選された朗誦と暗記', 'playlist_title': 'クルアーン音声リスト', 'playlist_desc': 'リピート再生やマイリスト作成', 'create_btn': '+ 作成',
      'pl_1_t': '守護とルキヤの章句', 'pl_1_s': '6項目 • 開端章、玉座の節、三つのクル',
      'pl_2_t': '金曜の夜と就寝前のスンナ', 'pl_2_s': '2項目 • 洞窟章(1-10) & 大権章(全節)',
      'pl_3_t': '朝の祝福と恵みの章', 'pl_3_s': '2項目 • 出来事章 & 慈悲あまねく御方章',
      'pl_4_t': 'ジュズ・アンマ暗記（短い章）', 'pl_4_s': '6項目 • 朝光章〜潤沢章',
      'reading_settings': '表示・音声設定', 'arabic_size': 'アラビア語文字サイズ', 'rasm_type': '書体 (Rasm)', 'reciter': '朗誦者 (カーリー)',
      'tajwid_color': 'カラー・タジュウィード', 'tajwid_guide': 'タジュウィード規則ガイド', 'show_latin': 'ローマ字読みを表示', 'show_translation': '翻訳を表示',
      'app_language': 'アプリ言語', 'close': '閉じる', 'cancel': 'キャンセル', 'exit_title': 'アプリを終了しますか？', 'exit_body': 'デジタル・クルアーンを終了してもよろしいですか？', 'exit_btn': '終了',
      'search_title': 'クルアーン検索', 'search_by': '検索対象:', 'cat_all': 'すべて', 'cat_surah': '章・節', 'cat_trans': '翻訳', 'cat_latin': 'ローマ字', 'cat_arab': 'アラビア語',
      'search_empty': '上の検索カテゴリを選択してキーワードを入力してください。',
      'info_title': 'アプリ情報とガイド',
      'info_2_t': 'クイックガイド', 'info_2_b': '• 節をタップするとしおり登録や音声再生ができます。\n• 章の横のダウンロードアイコンでオフライン再生が可能です。',
      'info_3_t': '検証済みデータ出典', 'info_3_b': '• 本文・タジュウィード: Quran.com & Tanzil Project.\n• 日本語訳: 三田了一訳 (Ryoichi Mita).',
      'sup_title': 'アプリへの謝意と開発支援', 'sup_desc': 'このアプリは軽快で快適、そして広告なしで使えるよう設計されています。任意のご支援はシステム維持に役立ち、ゴールドカードが有効になります。',
      'sup_adfree_title': '永久に広告なしを有効化', 'sup_adfree_desc': 'お好みのプランを選択すると、ゴールドカードが有効になりすべての広告が永久に非表示になります。',
      'sup_t1': 'ライト応援', 'sup_t2': 'フル応援', 'sup_t3': '開発パートナー', 'sup_again': 'もう一度応援を送る',
      'sup_gold_msg': 'アプリ開発の歩みにご参加いただきありがとうございます。ゴールドカードは永久に有効です。',
      'corr_title': '誤字の報告とお問い合わせ', 'corr_desc': '本文や翻訳の誤り、またはご意見がございましたら公式メールまでご連絡ください:',
      'notif_title': '礼拝の時間', 'notif_body': '礼拝の時間になりました。',
      'next_surah_btn': '次のスーラへ進む', 'jump_to': '移動', 'speed': '速度', 'repeat': 'リピート', 'limit': '停止位置',
    },
    'ko': {
      'app_title': '디지털 꾸란', 'tab_quran': '꾸란', 'tab_prayer': '예배시간', 'tab_playlist': '재생목록', 'tab_qibla': '끼블라', 'tab_bookmark': '북마크',
      'last_read': '마지막 읽은 곳', 'continue_read': '계속 읽기', 'search_hint': '수라 이름 또는 번호 검색...',
      'surah': '수라', 'juz': '주즈', 'page': '페이지', 'verses': '절', 'next_prayer': '다음 예배', 'city': '도시',
      'test_adhan': '아잔 듣기', 'test_notif': '알림 테스트', 'stop': '정지', 'ongoing': '현재', 'passed': '지남',
      'ago': '전', 'left': '남음', 'hour_short': '시간', 'min_short': '분',
      'p_imsak': '임사크', 'p_subuh': '파즈르', 'p_terbit': '일출', 'p_dzuhur': '주흐르', 'p_ashar': '아스르', 'p_maghrib': '마그립', 'p_isya': '이샤',
      'mode_adzan': '아잔', 'mode_alarm': '알람', 'mode_silent': '진동', 'mode_off': '끄기',
      'qibla_header': '끼블라 방향 나침반', 'qibla_angle': '끼블라 각도', 'device_heading': '기기 방향', 'kaaba_dist': '카바까지 거리',
      'qibla_tip': '정확한 측정을 위해 금속이나 자석에서 멀리 떨어뜨려 주세요.',
      'playlist_sub': '엄선된 암송 및 암기', 'playlist_title': '꾸란 오디오 재생목록', 'playlist_desc': '반복 재생 또는 나만의 목록 만들기', 'create_btn': '+ 만들기',
      'pl_1_t': '보호와 루끼야 구절', 'pl_1_s': '6개 항목 • 개경장, 옥좌의 절, 3 쿨',
      'pl_2_t': '금요일 밤과 취침 전 순나', 'pl_2_s': '2개 항목 • 동굴장(1-10) & 대권장(전체)',
      'pl_3_t': '아침의 축복과 은혜의 수라', 'pl_3_s': '2개 항목 • 사건장 & 자비로운 분장',
      'pl_4_t': '주즈 암마 암기 (짧은 수라)', 'pl_4_s': '6개 항목 • 아침빛장 ~ 풍요장',
      'reading_settings': '읽기 및 오디오 설정', 'arabic_size': '아랍어 글자 크기', 'rasm_type': '서체 (Rasm)', 'reciter': '암송자 (카리)',
      'tajwid_color': '컬러 타즈위드', 'tajwid_guide': '타즈위드 규칙 안내', 'show_latin': '발음 표기 표시', 'show_translation': '번역 표시',
      'app_language': '앱 언어', 'close': '닫기', 'cancel': '취소', 'exit_title': '앱을 종료하시겠습니까?', 'exit_body': '디지털 꾸란을 종료하시겠습니까?', 'exit_btn': '종료',
      'search_title': '꾸란 검색', 'search_by': '검색 기준:', 'cat_all': '전체', 'cat_surah': '수라 및 절', 'cat_trans': '번역', 'cat_latin': '발음', 'cat_arab': '아랍어 원문',
      'search_empty': '위에서 검색 카테고리를 선택하고 검색어를 입력하세요.',
      'info_title': '앱 정보 및 안내',
      'info_2_t': '빠른 사용 안내', 'info_2_b': '• 구절을 탭하여 북마크하거나 오디오를 재생하세요.\n• 수라 옆 다운로드 아이콘을 누르면 오프라인으로 들을 수 있습니다.',
      'info_3_t': '검증된 데이터 출처', 'info_3_b': '• 본문 및 타즈위드: Quran.com & Tanzil.\n• 번역: 공식 한국어 성꾸란 번역.',
      'sup_title': '앱 감사 및 개발 지원', 'sup_desc': '이 앱은 가볍고 쾌적하며 광고 없이 유지되도록 제작되었습니다. 자발적인 감사는 시스템 유지에 도움이 되며 골드 카드를 활성화합니다.',
      'sup_adfree_title': '평생 광고 제거 활성화', 'sup_adfree_desc': '원하는 금액을 선택하면 골드 카드가 활성화되고 모든 광고가 영구적으로 제거됩니다.',
      'sup_t1': '첫 응원', 'sup_t2': '든든한 응원', 'sup_t3': '개발 파트너', 'sup_again': '다시 응원 보내기',
      'sup_gold_msg': '앱 개발 여정에 함께해 주셔서 감사합니다. 골드 카드 상태가 영구적으로 활성화되었습니다.',
      'corr_title': '오탈자 제보 및 문의', 'corr_desc': '본문이나 번역의 오류를 발견하셨거나 의견이 있으시면 공식 이메일로 연락해 주세요:',
      'notif_title': '예배 시간', 'notif_body': '예배 시간이 되었습니다.',
      'next_surah_btn': '다음 수라로 계속하기', 'jump_to': '이동', 'speed': '속도', 'repeat': '반복', 'limit': '정지 제한',
    },
    'zh': {
      'app_title': '数字古兰经', 'tab_quran': '古兰经', 'tab_prayer': '礼拜时间', 'tab_playlist': '播放列表', 'tab_qibla': '朝向', 'tab_bookmark': '书签',
      'last_read': '上次阅读', 'continue_read': '继续阅读', 'search_hint': '搜索章名或章号...',
      'surah': '章', 'juz': '卷', 'page': '页', 'verses': '节', 'next_prayer': '下次礼拜', 'city': '城市',
      'test_adhan': '试听宣礼', 'test_notif': '测试通知', 'stop': '停止', 'ongoing': '当前', 'passed': '已过',
      'ago': '前', 'left': '后', 'hour_short': '小时', 'min_short': '分钟',
      'p_imsak': '封斋截止', 'p_subuh': '晨礼', 'p_terbit': '日出', 'p_dzuhur': '晌礼', 'p_ashar': '晡礼', 'p_maghrib': '昏礼', 'p_isya': '宵礼',
      'mode_adzan': '宣礼', 'mode_alarm': '闹钟', 'mode_silent': '静音', 'mode_off': '关闭',
      'qibla_header': '天房朝向指南针', 'qibla_angle': '朝向角度', 'device_heading': '手机朝向', 'kaaba_dist': '距天房',
      'qibla_tip': '请将手机远离金属或磁性物体以保持指南针准确。',
      'playlist_sub': '精选诵读与背诵', 'playlist_title': '古兰经音频列表', 'playlist_desc': '循环播放或创建个人播放列表', 'create_btn': '+ 新建',
      'pl_1_t': '护佑与祈福经文', 'pl_1_s': '6段 • 开端章、宝座经文、三保护章',
      'pl_2_t': '主麻夜与睡前圣行诵读', 'pl_2_s': '2段 • 山洞章(1-10)与国权章(全章)',
      'pl_3_t': '清晨吉庆与恩典章', 'pl_3_s': '2段 • 大事章与至仁主章(全章)',
      'pl_4_t': '第三十卷背诵（短章精选）', 'pl_4_s': '6段 • 上午章至多福章',
      'reading_settings': '阅读与音频设置', 'arabic_size': '阿拉伯语字号', 'rasm_type': '书写体 (Rasm)', 'reciter': '诵读者',
      'tajwid_color': '彩色泰吉威德', 'tajwid_guide': '泰吉威德规则指南', 'show_latin': '显示拼音注音', 'show_translation': '显示译文',
      'app_language': '应用语言', 'close': '关闭', 'cancel': '取消', 'exit_title': '退出应用？', 'exit_body': '确定要退出数字古兰经吗？', 'exit_btn': '退出',
      'search_title': '搜索古兰经', 'search_by': '搜索范围:', 'cat_all': '全部', 'cat_surah': '章与节', 'cat_trans': '译文', 'cat_latin': '拼音', 'cat_arab': '阿拉伯原文',
      'search_empty': '请选择上方搜索类别并输入关键词。',
      'info_title': '应用信息与指南',
      'info_2_t': '快速使用指南', 'info_2_b': '• 点击任意经文可添加书签或播放诵读。\n• 点击章名旁的下载图标即可离线收听。',
      'info_3_t': '权威数据来源', 'info_3_b': '• 经文与泰吉威德：Quran.com & Tanzil。\n• 中文译本：马坚先生权威译本。',
      'sup_title': '应用致谢与开发支持', 'sup_desc': '本应用旨在保持轻巧、舒适且无广告。您的自愿支持有助于系统维护并激活黄金卡。',
      'sup_adfree_title': '永久开启无广告模式', 'sup_adfree_desc': '选择任意支持档位即可激活黄金卡，永久移除所有广告。',
      'sup_t1': '初步支持', 'sup_t2': '全面支持', 'sup_t3': '开发伙伴', 'sup_again': '再次发送支持',
      'sup_gold_msg': '感谢您参与本应用的开发旅程。您的黄金卡状态已永久激活。',
      'corr_title': '文字勘误与联系', 'corr_desc': '如发现经文、译文有误或有任何建议，请通过官方邮箱联系我们：',
      'notif_title': '礼拜时间', 'notif_body': '礼拜时间已到，请按时礼拜。',
      'next_surah_btn': '继续阅读下一章', 'jump_to': '跳转至', 'speed': '语速', 'repeat': '重复', 'limit': '停止限制',
    },
    'fr': {
      'app_title': 'Coran Numérique', 'tab_quran': 'Coran', 'tab_prayer': 'Prière', 'tab_playlist': 'Listes', 'tab_qibla': 'Qibla', 'tab_bookmark': 'Favoris',
      'last_read': 'Dernière lecture', 'continue_read': 'Continuer', 'search_hint': 'Filtrer une sourate (ex. Kahf, 18)...',
      'surah': 'Sourate', 'juz': 'Juz', 'page': 'Page', 'verses': 'Versets', 'next_prayer': 'Suivante', 'city': 'Ville',
      'test_adhan': 'Tester Adhan', 'test_notif': 'Tester Alerte', 'stop': 'Stop', 'ongoing': 'En cours', 'passed': 'Passée',
      'ago': 'écoulé', 'left': 'restant', 'hour_short': 'h', 'min_short': 'min',
      'p_imsak': 'Imsak', 'p_subuh': 'Fajr', 'p_terbit': 'Lever', 'p_dzuhur': 'Dhuhr', 'p_ashar': 'Asr', 'p_maghrib': 'Maghrib', 'p_isya': 'Isha',
      'mode_adzan': 'Adhan', 'mode_alarm': 'Alarme', 'mode_silent': 'Silencieux', 'mode_off': 'Désactivé',
      'qibla_header': 'Boussole de la Qibla', 'qibla_angle': 'Angle Qibla', 'device_heading': 'Direction', 'kaaba_dist': 'Vers Kaaba',
      'qibla_tip': 'Éloignez votre téléphone de tout objet métallique ou magnétique.',
      'playlist_sub': 'Récitations et Mémorisation', 'playlist_title': 'Listes Audio du Coran', 'playlist_desc': 'Écoute en boucle ou liste personnalisée', 'create_btn': '+ Créer',
      'pl_1_t': 'Versets de Protection & Roqya', 'pl_1_s': '6 passages • Al-Fatihah, Ayat Kursi, 3 Quls',
      'pl_2_t': 'Sunnah du Vendredi & Avant Dormir', 'pl_2_s': '2 passages • Al-Kahf (1-10) & Al-Mulk',
      'pl_3_t': 'Bénédictions du Matin', 'pl_3_s': "2 passages • Al-Waqi'ah & Ar-Rahman",
      'pl_4_t': "Mémorisation Juz 'Amma", 'pl_4_s': '6 passages • Ad-Dhuha à Al-Kautsar',
      'reading_settings': 'Paramètres de Lecture & Audio', 'arabic_size': 'Taille Texte Arabe', 'rasm_type': 'Calligraphie (Rasm)', 'reciter': 'Récitateur',
      'tajwid_color': 'Tajwid en Couleur', 'tajwid_guide': 'Guide des Règles de Tajwid', 'show_latin': 'Afficher Translittération', 'show_translation': 'Afficher Traduction',
      'app_language': "Langue de l'application", 'close': 'Fermer', 'cancel': 'Annuler', 'exit_title': "Quitter l'application ?", 'exit_body': 'Voulez-vous vraiment quitter Coran Numérique ?', 'exit_btn': 'Quitter',
      'search_title': 'Rechercher dans le Coran', 'search_by': 'Rechercher par :', 'cat_all': 'Tout', 'cat_surah': 'Sourate & Verset', 'cat_trans': 'Traduction', 'cat_latin': 'Translittération', 'cat_arab': 'Texte Arabe',
      'search_empty': 'Choisissez une catégorie ci-dessus et saisissez votre recherche.',
      'info_title': 'Infos & Guide',
      'info_2_t': 'Guide Rapide', 'info_2_b': '• Touchez un verset pour le mettre en favori.\n• Téléchargez une sourate pour une écoute hors ligne.',
      'info_3_t': 'Sources Vérifiées', 'info_3_b': '• Texte : Quran.com & Tanzil.\n• Traduction : Muhammad Hamidullah.',
      'sup_title': 'Appréciation & Développement', 'sup_desc': 'Conçue pour rester légère, confortable et sans publicité. Votre appréciation volontaire soutient la maintenance et active la Carte Or.',
      'sup_adfree_title': 'Activer Sans Publicité à Vie', 'sup_adfree_desc': 'Choisissez le montant de votre choix pour activer la Carte Or et supprimer toutes les publicités à vie.',
      'sup_t1': 'Soutien Initial', 'sup_t2': 'Plein Soutien', 'sup_t3': 'Partenaire', 'sup_again': 'Envoyer une Appréciation',
      'sup_gold_msg': "Merci de faire partie de l'aventure de développement. Votre statut Carte Or est actif à vie.",
      'corr_title': 'Correction & Contact', 'corr_desc': "Si vous remarquez une erreur de texte ou avez une suggestion, contactez notre e-mail officiel :",
      'notif_title': 'Heure de Prière', 'notif_body': "C'est l'heure de la prière.",
      'next_surah_btn': 'Sourate Suivante', 'jump_to': 'Aller à', 'speed': 'Vitesse', 'repeat': 'Répéter', 'limit': 'Limite',
    },
    'es': {
      'app_title': 'Corán Digital', 'tab_quran': 'Corán', 'tab_prayer': 'Oración', 'tab_playlist': 'Listas', 'tab_qibla': 'Qibla', 'tab_bookmark': 'Marcadores',
      'last_read': 'Última lectura', 'continue_read': 'Continuar', 'search_hint': 'Buscar sura (ej. Kahf, 18)...',
      'surah': 'Sura', 'juz': 'Juz', 'page': 'Página', 'verses': 'Aleyas', 'next_prayer': 'Siguiente', 'city': 'Ciudad',
      'test_adhan': 'Probar Adhan', 'test_notif': 'Probar Alerta', 'stop': 'Detener', 'ongoing': 'Ahora', 'passed': 'Pasada',
      'ago': 'atrás', 'left': 'restante', 'hour_short': 'h', 'min_short': 'min',
      'p_imsak': 'Imsak', 'p_subuh': 'Fajr', 'p_terbit': 'Amanecer', 'p_dzuhur': 'Dhuhr', 'p_ashar': 'Asr', 'p_maghrib': 'Maghrib', 'p_isya': 'Isha',
      'mode_adzan': 'Adhan', 'mode_alarm': 'Alarma', 'mode_silent': 'Silencio', 'mode_off': 'Apagado',
      'qibla_header': 'Brújula de la Qibla', 'qibla_angle': 'Ángulo Qibla', 'device_heading': 'Dirección', 'kaaba_dist': 'A la Kaaba',
      'qibla_tip': 'Mantenga el teléfono alejado de metales o imanes para mayor precisión.',
      'playlist_sub': 'Recitaciones y Memorización', 'playlist_title': 'Listas de Audio del Corán', 'playlist_desc': 'Repetición o lista personalizada', 'create_btn': '+ Crear',
      'pl_1_t': 'Aleyas de Protección y Ruqyah', 'pl_1_s': '6 partes • Al-Fatihah, Ayat Kursi, 3 Quls',
      'pl_2_t': 'Sunnah del Viernes y Antes de Dormir', 'pl_2_s': '2 partes • Al-Kahf (1-10) y Al-Mulk',
      'pl_3_t': 'Bendiciones de la Mañana', 'pl_3_s': "2 partes • Al-Waqi'ah y Ar-Rahman",
      'pl_4_t': "Memorización Juz 'Amma", 'pl_4_s': '6 partes • Ad-Dhuha a Al-Kautsar',
      'reading_settings': 'Ajustes de Lectura y Audio', 'arabic_size': 'Tamaño Texto Árabe', 'rasm_type': 'Escritura (Rasm)', 'reciter': 'Recitador',
      'tajwid_color': 'Taywid en Color', 'tajwid_guide': 'Guía de Reglas de Taywid', 'show_latin': 'Mostrar Transliteración', 'show_translation': 'Mostrar Traducción',
      'app_language': 'Idioma de la App', 'close': 'Cerrar', 'cancel': 'Cancelar', 'exit_title': '¿Salir de la aplicación?', 'exit_body': '¿Seguro que desea salir de Corán Digital?', 'exit_btn': 'Salir',
      'search_title': 'Buscar en el Corán', 'search_by': 'Buscar por:', 'cat_all': 'Todo', 'cat_surah': 'Sura y Aleya', 'cat_trans': 'Traducción', 'cat_latin': 'Transliteración', 'cat_arab': 'Texto Árabe',
      'search_empty': 'Seleccione una categoría arriba e ingrese su búsqueda.',
      'info_title': 'Información y Guía',
      'info_2_t': 'Guía Rápida', 'info_2_b': '• Toque cualquier aleya para marcarla.\n• Descargue una sura para escuchar sin conexión.',
      'info_3_t': 'Fuentes Verificadas', 'info_3_b': '• Texto: Quran.com & Tanzil.\n• Traducción: Sheikh Isa Garcia.',
      'sup_title': 'Apreciación y Desarrollo', 'sup_desc': 'Diseñada para mantenerse ligera, cómoda y sin anuncios. Su apreciación voluntaria apoya el mantenimiento del sistema y activa la Tarjeta Dorada.',
      'sup_adfree_title': 'Activar Sin Anuncios para Siempre', 'sup_adfree_desc': 'Elija cualquier nivel de apreciación para activar la Tarjeta Dorada y eliminar todos los anuncios para siempre.',
      'sup_t1': 'Apoyo Inicial', 'sup_t2': 'Apoyo Total', 'sup_t3': 'Socio Desarrollador', 'sup_again': 'Enviar Apreciación de Nuevo',
      'sup_gold_msg': 'Gracias por ser parte de nuestro camino de desarrollo. Su estado de Tarjeta Dorada está activo permanentemente.',
      'corr_title': 'Corrección de Texto y Contacto', 'corr_desc': 'Si encuentra algún error en el texto o traducción, contáctenos en nuestro correo oficial:',
      'notif_title': 'Hora de Oración', 'notif_body': 'Es hora de realizar la oración.',
      'next_surah_btn': 'Continuar a la Siguiente Sura', 'jump_to': 'Ir a', 'speed': 'Velocidad', 'repeat': 'Repetir', 'limit': 'Límite',
    },
    'de': {
      'app_title': 'Digitaler Koran', 'tab_quran': 'Koran', 'tab_prayer': 'Gebet', 'tab_playlist': 'Listen', 'tab_qibla': 'Qibla', 'tab_bookmark': 'Lesezeichen',
      'last_read': 'Zuletzt gelesen', 'continue_read': 'Fortsetzen', 'search_hint': 'Sure suchen (z.B. Kahf, 18)...',
      'surah': 'Sure', 'juz': 'Juz', 'page': 'Seite', 'verses': 'Verse', 'next_prayer': 'Nächstes', 'city': 'Stadt',
      'test_adhan': 'Adhan testen', 'test_notif': 'Alarm testen', 'stop': 'Stopp', 'ongoing': 'Jetzt', 'passed': 'Vorbei',
      'ago': 'her', 'left': 'verbleibend', 'hour_short': 'Std', 'min_short': 'Min',
      'p_imsak': 'Imsak', 'p_subuh': 'Fadschr', 'p_terbit': 'Sonnenaufgang', 'p_dzuhur': 'Dhuhr', 'p_ashar': 'Asr', 'p_maghrib': 'Maghrib', 'p_isya': 'Ischa',
      'mode_adzan': 'Adhan', 'mode_alarm': 'Alarm', 'mode_silent': 'Lautlos', 'mode_off': 'Aus',
      'qibla_header': 'Qibla-Kompass', 'qibla_angle': 'Qibla-Winkel', 'device_heading': 'Ausrichtung', 'kaaba_dist': 'Zur Kaaba',
      'qibla_tip': 'Halten Sie das Telefon fern von Metall oder Magneten.',
      'playlist_sub': 'Ausgewählte Rezitationen', 'playlist_title': 'Koran-Audio-Listen', 'playlist_desc': 'Wiederholung oder eigene Liste erstellen', 'create_btn': '+ Neu',
      'pl_1_t': 'Schutz- und Ruqya-Verse', 'pl_1_s': '6 Teile • Al-Fatihah, Ayat Kursi, 3 Quls',
      'pl_2_t': 'Freitagnacht & Vor dem Schlafen', 'pl_2_s': '2 Teile • Al-Kahf (1-10) & Al-Mulk',
      'pl_3_t': 'Morgensegen & Versorgung', 'pl_3_s': "2 Teile • Al-Waqi'ah & Ar-Rahman",
      'pl_4_t': "Juz 'Amma Auswendiglernen", 'pl_4_s': '6 Teile • Ad-Dhuha bis Al-Kautsar',
      'reading_settings': 'Lese- & Audioeinstellungen', 'arabic_size': 'Arabische Schriftgröße', 'rasm_type': 'Schriftart (Rasm)', 'reciter': 'Rezitator',
      'tajwid_color': 'Farbiges Tadschwid', 'tajwid_guide': 'Tadschwid-Regeln', 'show_latin': 'Transliteration anzeigen', 'show_translation': 'Übersetzung anzeigen',
      'app_language': 'App-Sprache', 'close': 'Schließen', 'cancel': 'Abbrechen', 'exit_title': 'App beenden?', 'exit_body': 'Möchten Sie Digitaler Koran wirklich beenden?', 'exit_btn': 'Beenden',
      'search_title': 'Koran durchsuchen', 'search_by': 'Suchen nach:', 'cat_all': 'Alle', 'cat_surah': 'Sure & Vers', 'cat_trans': 'Übersetzung', 'cat_latin': 'Transliteration', 'cat_arab': 'Arabischer Text',
      'search_empty': 'Wählen Sie oben eine Kategorie und geben Sie einen Suchbegriff ein.',
      'info_title': 'App-Info & Anleitung',
      'info_2_t': 'Kurzanleitung', 'info_2_b': '• Tippen Sie auf einen Vers für Lesezeichen.\n• Laden Sie Suren für Offline-Wiedergabe herunter.',
      'info_3_t': 'Geprüfte Quellen', 'info_3_b': '• Text: Quran.com & Tanzil.\n• Übersetzung: Bubenheim & Elyas.',
      'sup_title': 'Wertschätzung & Entwicklung', 'sup_desc': 'Entwickelt, um leicht, angenehm und werbefrei zu bleiben. Ihre freiwillige Wertschätzung unterstützt die Systempflege und aktiviert die Gold-Karte.',
      'sup_adfree_title': 'Dauerhaft Werbefrei Aktivieren', 'sup_adfree_desc': 'Wählen Sie eine beliebige Wertschätzungsstufe, um die Gold-Karte zu aktivieren und alle Anzeigen dauerhaft zu entfernen.',
      'sup_t1': 'Starthilfe', 'sup_t2': 'Volle Hilfe', 'sup_t3': 'Entwicklungspartner', 'sup_again': 'Erneut Wertschätzung senden',
      'sup_gold_msg': 'Vielen Dank, dass Sie Teil unserer Entwicklungsreise sind. Ihr Gold-Karten-Status ist dauerhaft aktiv.',
      'corr_title': 'Textkorrektur & Kontakt', 'corr_desc': 'Wenn Sie einen Fehler im Text finden oder Feedback haben, kontaktieren Sie unsere offizielle E-Mail:',
      'notif_title': 'Gebetszeit', 'notif_body': 'Die Gebetszeit hat begonnen.',
      'next_surah_btn': 'Weiter zur nächsten Sure', 'jump_to': 'Gehe zu', 'speed': 'Tempo', 'repeat': 'Wiederholen', 'limit': 'Limit',
    },
    'ru': {
      'app_title': 'Цифровой Коран', 'tab_quran': 'Коран', 'tab_prayer': 'Намаз', 'tab_playlist': 'Плейлист', 'tab_qibla': 'Кибла', 'tab_bookmark': 'Закладки',
      'last_read': 'Последнее чтение', 'continue_read': 'Продолжить', 'search_hint': 'Поиск суры (напр. Кахф, 18)...',
      'surah': 'Сура', 'juz': 'Джуз', 'page': 'Страница', 'verses': 'Аяты', 'next_prayer': 'Следующий', 'city': 'Город',
      'test_adhan': 'Тест Азана', 'test_notif': 'Тест уведомл.', 'stop': 'Стоп', 'ongoing': 'Сейчас', 'passed': 'Прошло',
      'ago': 'назад', 'left': 'осталось', 'hour_short': 'ч', 'min_short': 'мин',
      'p_imsak': 'Имсак', 'p_subuh': 'Фаджр', 'p_terbit': 'Восход', 'p_dzuhur': 'Зухр', 'p_ashar': 'Аср', 'p_maghrib': 'Магриб', 'p_isya': 'Иша',
      'mode_adzan': 'Азан', 'mode_alarm': 'Будильник', 'mode_silent': 'Без звука', 'mode_off': 'Выкл',
      'qibla_header': 'Компас направления Киблы', 'qibla_angle': 'Угол Киблы', 'device_heading': 'Направление', 'kaaba_dist': 'До Каабы',
      'qibla_tip': 'Держите телефон подальше от металла и магнитов для точности.',
      'playlist_sub': 'Избранное чтение и заучивание', 'playlist_title': 'Аудио плейлисты Корана', 'playlist_desc': 'Повторное прослушивание или свой список', 'create_btn': '+ Создать',
      'pl_1_t': 'Аяты защиты и Рукья', 'pl_1_s': '6 частей • Аль-Фатиха, Аят аль-Курси, 3 Куль',
      'pl_2_t': 'Сунна пятничной ночи и перед сном', 'pl_2_s': '2 части • Аль-Кахф (1-10) и Аль-Мульк',
      'pl_3_t': 'Утреннее благословение и удел', 'pl_3_s': "2 части • Аль-Ваки'а и Ар-Рахман",
      'pl_4_t': "Заучивание Джуз 'Амма", 'pl_4_s': '6 частей • От Ад-Духа до Аль-Каусар',
      'reading_settings': 'Настройки чтения и аудио', 'arabic_size': 'Размер арабского шрифта', 'rasm_type': 'Шрифт (Расм)', 'reciter': 'Чтец (Кари)',
      'tajwid_color': 'Цветной Таджвид', 'tajwid_guide': 'Правила Таджвида', 'show_latin': 'Показать транслитерацию', 'show_translation': 'Показать перевод',
      'app_language': 'Язык приложения', 'close': 'Закрыть', 'cancel': 'Отмена', 'exit_title': 'Выйти из приложения?', 'exit_body': 'Вы уверены, что хотите выйти из Цифрового Корана?', 'exit_btn': 'Выйти',
      'search_title': 'Поиск по Корану', 'search_by': 'Искать по:', 'cat_all': 'Все', 'cat_surah': 'Сура и аят', 'cat_trans': 'Перевод', 'cat_latin': 'Транслитерация', 'cat_arab': 'Арабский текст',
      'search_empty': 'Выберите категорию выше и введите слово для поиска.',
      'info_title': 'Информация и руководство',
      'info_2_t': 'Краткое руководство', 'info_2_b': '• Нажмите на аят для закладки.\n• Скачайте суру для прослушивания офлайн.',
      'info_3_t': 'Проверенные источники', 'info_3_b': '• Текст: Quran.com & Tanzil.\n• Перевод: Эльмир Кулиев.',
      'sup_title': 'Благодарность и развитие', 'sup_desc': 'Создано, чтобы оставаться легким, удобным и без рекламы. Ваша добровольная благодарность помогает развитию и активирует Золотую карту.',
      'sup_adfree_title': 'Отключить рекламу навсегда', 'sup_adfree_desc': 'Выберите любой уровень поддержки, чтобы активировать Золотую карту и навсегда убрать всю рекламу.',
      'sup_t1': 'Начальная помощь', 'sup_t2': 'Полная помощь', 'sup_t3': 'Партнер развития', 'sup_again': 'Отправить благодарность снова',
      'sup_gold_msg': 'Спасибо, что стали частью развития нашего приложения. Статус Золотой карты активен навсегда.',
      'corr_title': 'Исправление текста и контакты', 'corr_desc': 'Если вы заметили ошибку в тексте или переводе, напишите на нашу официальную почту:',
      'notif_title': 'Время намаза', 'notif_body': 'Наступило время намаза.',
      'next_surah_btn': 'Перейти к следующей суре', 'jump_to': 'Перейти', 'speed': 'Скорость', 'repeat': 'Повтор', 'limit': 'Лимит',
    },
    'bn': {
      'app_title': 'ডিজিটাল কুরআন', 'tab_quran': 'কুরআন', 'tab_prayer': 'নামাজ', 'tab_playlist': 'প্লেলিস্ট', 'tab_qibla': 'কিবলা', 'tab_bookmark': 'বুকমার্ক',
      'last_read': 'সর্বশেষ পাঠ', 'continue_read': 'পড়ুন', 'search_hint': 'সূরা খুঁজুন (যেমন কাহফ, ১৮)...',
      'surah': 'সূরা', 'juz': 'পারা', 'page': 'পৃষ্ঠা', 'verses': 'আয়াত', 'next_prayer': 'পরবর্তী', 'city': 'শহর',
      'test_adhan': 'আজান পরীক্ষা', 'test_notif': 'নোটিফিকেশন পরীক্ষা', 'stop': 'থামান', 'ongoing': 'এখন', 'passed': 'শেষ হয়েছে',
      'ago': 'আগে', 'left': 'বাকি', 'hour_short': 'ঘণ্টা', 'min_short': 'মিনিট',
      'p_imsak': 'সেহরি', 'p_subuh': 'ফজর', 'p_terbit': 'সূর্যোদয়', 'p_dzuhur': 'যোহর', 'p_ashar': 'আসর', 'p_maghrib': 'মাগরিব', 'p_isya': 'ইশা',
      'mode_adzan': 'আজান', 'mode_alarm': 'অ্যালার্ম', 'mode_silent': 'নীরব', 'mode_off': 'বন্ধ',
      'qibla_header': 'কিবলা কম্পাস', 'qibla_angle': 'কিবলা কোণ', 'device_heading': 'দিকনির্দেশ', 'kaaba_dist': 'কাবার দূরত্ব',
      'qibla_tip': 'সঠিক দিকনির্দেশের জন্য ফোনটি ধাতু ও চুম্বক থেকে দূরে রাখুন।',
      'playlist_sub': 'নির্বাচিত তিলাওয়াত ও হিফজ', 'playlist_title': 'কুরআন অডিও প্লেলিস্ট', 'playlist_desc': 'পুনরাবৃত্তি বা নিজের তালিকা তৈরি করুন', 'create_btn': '+ তৈরি',
      'pl_1_t': 'সুরক্ষা ও রুকইয়াহ আয়াত', 'pl_1_s': '৬টি অংশ • ফাতিহা, আয়াতুল কুরসি, ৩ কুল',
      'pl_2_t': 'জুমার রাত ও ঘুমের আগের সুন্নাহ', 'pl_2_s': '২টি অংশ • কাহফ (১-১০) ও মুলক',
      'pl_3_t': 'সকালের বরকত ও রিজিকের সূরা', 'pl_3_s': '২টি অংশ • ওয়াকিয়াহ ও আর-রহমান',
      'pl_4_t': 'আমপারা মুখস্থ (ছোট সূরা)', 'pl_4_s': '৬টি অংশ • আদ-দুহা থেকে আল-কাউসার',
      'reading_settings': 'পাঠ ও অডিও সেটিংস', 'arabic_size': 'আরবি ফন্ট সাইজ', 'rasm_type': 'লিখনরীতি (রসম)', 'reciter': 'কারী',
      'tajwid_color': 'রঙিন তাজবিদ', 'tajwid_guide': 'তাজবিদ নিয়মাবলী', 'show_latin': 'উচ্চারণ দেখান', 'show_translation': 'অনুবাদ দেখান',
      'app_language': 'অ্যাপের ভাষা', 'close': 'বন্ধ', 'cancel': 'বাতিল', 'exit_title': 'অ্যাপ থেকে বের হবেন?', 'exit_body': 'আপনি কি নিশ্চিত যে আপনি বের হতে চান?', 'exit_btn': 'বের হন',
      'search_title': 'কুরআন অনুসন্ধান', 'search_by': 'অনুসন্ধানের ধরন:', 'cat_all': 'সব', 'cat_surah': 'সূরা ও আয়াত', 'cat_trans': 'অনুবাদ', 'cat_latin': 'উচ্চারণ', 'cat_arab': 'আরবি পাঠ',
      'search_empty': 'উপর থেকে বিভাগ নির্বাচন করে শব্দ লিখুন।',
      'info_title': 'অ্যাপ তথ্য ও নির্দেশিকা',
      'info_2_t': 'দ্রুত নির্দেশিকা', 'info_2_b': '• বুকমার্ক করতে যেকোনো আয়াতে ট্যাপ করুন।\n• অফলাইনে শুনতে ডাউনলোড আইকনে চাপুন।',
      'info_3_t': 'যাচাইকৃত তথ্যসূত্র', 'info_3_b': '• পাঠ ও তাজবিদ: Quran.com & Tanzil.\n• অনুবাদ: তাইসিরুল কুরআন।',
      'sup_title': 'অ্যাপ প্রশংসা ও উন্নয়ন', 'sup_desc': 'অ্যাপটি হালকা, আরামদায়ক এবং বিজ্ঞাপনমুক্ত রাখার জন্য তৈরি করা হয়েছে। আপনার স্বেচ্ছা প্রশংসা সিস্টেম রক্ষণাবেক্ষণে সহায়তা করে এবং গোল্ড কার্ড সক্রিয় করে।',
      'sup_adfree_title': 'চিরতরে বিজ্ঞাপনমুক্ত করুন', 'sup_adfree_desc': 'গোল্ড কার্ড সক্রিয় করতে এবং চিরতরে সব বিজ্ঞাপন সরাতে আপনার পছন্দমতো যেকোনো স্তর বেছে নিন।',
      'sup_t1': 'প্রাথমিক সহায়তা', 'sup_t2': 'পূর্ণ সহায়তা', 'sup_t3': 'উন্নয়ন অংশীদার', 'sup_again': 'আবার প্রশংসা পাঠান',
      'sup_gold_msg': 'আমাদের উন্নয়ন যাত্রার অংশ হওয়ার জন্য ধন্যবাদ। আপনার গোল্ড কার্ড স্ট্যাটাস স্থায়ীভাবে সক্রিয়।',
      'corr_title': 'বানান সংশোধন ও যোগাযোগ', 'corr_desc': 'আয়াত বা অনুবাদে কোনো ভুল দেখলে আমাদের অফিসিয়াল ইমেইলে জানান:',
      'notif_title': 'নামাজের সময়', 'notif_body': 'নামাজের সময় হয়েছে।',
      'next_surah_btn': 'পরবর্তী সূরায় যান', 'jump_to': 'যান', 'speed': 'গতি', 'repeat': 'পুনরাবৃত্তি', 'limit': 'সীমা',
    },
    'hi': {
      'app_title': 'डिजिटल क़ुरआन', 'tab_quran': 'क़ुरआन', 'tab_prayer': 'नमाज़', 'tab_playlist': 'प्लेलिस्ट', 'tab_qibla': 'क़िबला', 'tab_bookmark': 'बुकमार्क',
      'last_read': 'आख़िरी तिलावत', 'continue_read': 'जारी रखें', 'search_hint': 'सूरह खोजें (जैसे कहफ़, 18)...',
      'surah': 'सूरह', 'juz': 'पारा', 'page': 'पृष्ठ', 'verses': 'आयतें', 'next_prayer': 'अगली नमाज़', 'city': 'शहर',
      'test_adhan': 'अज़ान टेस्ट', 'test_notif': 'अलर्ट टेस्ट', 'stop': 'रोकें', 'ongoing': 'अभी', 'passed': 'बीत चुका',
      'ago': 'पहले', 'left': 'बाक़ी', 'hour_short': 'घं', 'min_short': 'मि',
      'p_imsak': 'सहरी', 'p_subuh': 'फ़ज्र', 'p_terbit': 'तुलू', 'p_dzuhur': 'ज़ुहर', 'p_ashar': 'अस्र', 'p_maghrib': 'मग़रिब', 'p_isya': 'इशा',
      'mode_adzan': 'अज़ान', 'mode_alarm': 'अलार्म', 'mode_silent': 'शांत', 'mode_off': 'बंद',
      'qibla_header': 'क़िबला कंपास', 'qibla_angle': 'क़िबला कोण', 'device_heading': 'फ़ोन दिशा', 'kaaba_dist': 'काबा की दूरी',
      'qibla_tip': 'सटीक दिशा के लिए फ़ोन को धातु और चुंबक से दूर रखें।',
      'playlist_sub': 'चुनिंदा तिलावत और हिफ़्ज़', 'playlist_title': 'क़ुरआन ऑडियो प्लेलिस्ट', 'playlist_desc': 'दोहराव या अपनी प्लेलिस्ट बनाएं', 'create_btn': '+ बनाएं',
      'pl_1_t': 'हिफ़ाज़त और रुक़याह की आयतें', 'pl_1_s': '6 भाग • फ़ातिहा, आयतुल कुर्सी, 3 क़ुल',
      'pl_2_t': 'जुमा रात और सोने से पहले की सुन्नत', 'pl_2_s': '2 भाग • कहफ़ (1-10) और मुल्क',
      'pl_3_t': 'सुबह की बरकत और रिज़्क़ की सूरह', 'pl_3_s': '2 भाग • वाक़िआ और रहमान',
      'pl_4_t': 'पारा अम्मा हिफ़्ज़ (छोटी सूरह)', 'pl_4_s': '6 भाग • अद-दुहा से अल-कौसर तक',
      'reading_settings': 'पठन और ऑडियो सेटिंग्स', 'arabic_size': 'अरबी फ़ॉन्ट आकार', 'rasm_type': 'लिपि (रस्म)', 'reciter': 'क़ारी',
      'tajwid_color': 'रंगीन तजवीद', 'tajwid_guide': 'तजवीद नियम मार्गदर्शिका', 'show_latin': 'रोमन उच्चारण दिखाएं', 'show_translation': 'अनुवाद दिखाएं',
      'app_language': 'ऐप की भाषा', 'close': 'बंद करें', 'cancel': 'रद्द करें', 'exit_title': 'ऐप से बाहर निकलें?', 'exit_body': 'क्या आप वाकई डिजिटल क़ुरआन से बाहर निकलना चाहते हैं?', 'exit_btn': 'बाहर निकलें',
      'search_title': 'क़ुरआन खोजें', 'search_by': 'खोज का प्रकार:', 'cat_all': 'सभी', 'cat_surah': 'सूरह और आयत', 'cat_trans': 'अनुवाद', 'cat_latin': 'उच्चारण', 'cat_arab': 'अरबी पाठ',
      'search_empty': 'ऊपर से श्रेणी चुनें और शब्द लिखें।',
      'info_title': 'ऐप जानकारी और गाइड',
      'info_2_t': 'त्वरित गाइड', 'info_2_b': '• बुकमार्क के लिए किसी भी आयत पर टैप करें।\n• ऑफ़लाइन सुनने के लिए डाउनलोड आइकन दबाएं।',
      'info_3_t': 'सत्यापित स्रोत', 'info_3_b': '• पाठ और तजवीद: Quran.com & Tanzil.\n• अनुवाद: प्रामाणिक हिंदी अनुवाद।',
      'sup_title': 'ऐप सराहना और विकास', 'sup_desc': 'यह ऐप हल्का, आरामदायक और विज्ञापन-मुक्त रहने के लिए बनाया गया है। आपकी स्वैच्छिक सराहना सिस्टम रखरखाव में मदद करती है और गोल्ड कार्ड सक्रिय करती है।',
      'sup_adfree_title': 'हमेशा के लिए विज्ञापन-मुक्त करें', 'sup_adfree_desc': 'गोल्ड कार्ड सक्रिय करने और सभी विज्ञापनों को स्थायी रूप से हटाने के लिए अपनी पसंद का कोई भी विकल्प चुनें।',
      'sup_t1': 'प्रारंभिक सहयोग', 'sup_t2': 'पूर्ण सहयोग', 'sup_t3': 'विकास भागीदार', 'sup_again': 'फिर से सराहना भेजें',
      'sup_gold_msg': 'हमारी विकास यात्रा का हिस्सा बनने के लिए धन्यवाद। आपका गोल्ड कार्ड स्टेटस स्थायी रूप से सक्रिय है।',
      'corr_title': 'लेखन सुधार और संपर्क', 'corr_desc': 'यदि आपको पाठ या अनुवाद में कोई त्रुटि दिखे तो हमारे आधिकारिक ईमेल पर संपर्क करें:',
      'notif_title': 'नमाज़ का समय', 'notif_body': 'नमाज़ का समय हो गया है।',
      'next_surah_btn': 'अगली सूरह पर जाएं', 'jump_to': 'जाएं', 'speed': 'गति', 'repeat': 'दोहराव', 'limit': 'सीमा',
    },
    'nl': {
      'app_title': 'Digitale Koran', 'tab_quran': 'Koran', 'tab_prayer': 'Gebed', 'tab_playlist': 'Lijsten', 'tab_qibla': 'Qibla', 'tab_bookmark': 'Bladwijzers',
      'last_read': 'Laatst gelezen', 'continue_read': 'Doorgaan', 'search_hint': 'Zoek soera (bijv. Kahf, 18)...',
      'surah': 'Soera', 'juz': 'Djoez', 'page': 'Pagina', 'verses': 'Verzen', 'next_prayer': 'Volgende', 'city': 'Stad',
      'test_adhan': 'Test Adhan', 'test_notif': 'Test Melding', 'stop': 'Stop', 'ongoing': 'Nu', 'passed': 'Voorbij',
      'ago': 'geleden', 'left': 'resterend', 'hour_short': 'u', 'min_short': 'min',
      'p_imsak': 'Imsak', 'p_subuh': 'Fadjr', 'p_terbit': 'Zonsopgang', 'p_dzuhur': 'Dhoehr', 'p_ashar': 'Asr', 'p_maghrib': 'Maghrib', 'p_isya': 'Isja',
      'mode_adzan': 'Adhan', 'mode_alarm': 'Alarm', 'mode_silent': 'Stil', 'mode_off': 'Uit',
      'qibla_header': 'Qibla-kompas', 'qibla_angle': 'Qibla-hoek', 'device_heading': 'Richting', 'kaaba_dist': 'Naar Kaäba',
      'qibla_tip': 'Houd uw telefoon uit de buurt van metaal of magneten.',
      'playlist_sub': 'Geselecteerde Recitaties', 'playlist_title': 'Koran Audiolijsten', 'playlist_desc': 'Herhaal of maak uw eigen afspeellijst', 'create_btn': '+ Nieuw',
      'pl_1_t': 'Bescherming & Roqya Verzen', 'pl_1_s': '6 delen • Al-Fatihah, Ayat Kursi, 3 Quls',
      'pl_2_t': 'Vrijdagnacht & Voor het Slapen', 'pl_2_s': '2 delen • Al-Kahf (1-10) & Al-Mulk',
      'pl_3_t': 'Ochtendzegeningen', 'pl_3_s': "2 delen • Al-Waqi'ah & Ar-Rahman",
      'pl_4_t': "Djoez 'Amma Memorisatie", 'pl_4_s': '6 delen • Ad-Dhuha tot Al-Kautsar',
      'reading_settings': 'Lees- & Audio-instellingen', 'arabic_size': 'Arabische Tekstgrootte', 'rasm_type': 'Schrift (Rasm)', 'reciter': 'Reciteur',
      'tajwid_color': 'Gekleurde Tajwied', 'tajwid_guide': 'Tajwied Regels', 'show_latin': 'Transliteratie tonen', 'show_translation': 'Vertaling tonen',
      'app_language': 'App-taal', 'close': 'Sluiten', 'cancel': 'Annuleren', 'exit_title': 'App afsluiten?', 'exit_body': 'Weet u zeker dat u Digitale Koran wilt afsluiten?', 'exit_btn': 'Afsluiten',
      'search_title': 'Zoeken in de Koran', 'search_by': 'Zoeken op:', 'cat_all': 'Alles', 'cat_surah': 'Soera & Vers', 'cat_trans': 'Vertaling', 'cat_latin': 'Transliteratie', 'cat_arab': 'Arabische Tekst',
      'search_empty': 'Kies hierboven een categorie en typ uw zoekterm.',
      'info_title': 'App Info & Gids',
      'info_2_t': 'Snelstartgids', 'info_2_b': '• Tik op een vers voor bladwijzers.\n• Download een soera om offline te luisteren.',
      'info_3_t': 'Geverifieerde Bronnen', 'info_3_b': '• Tekst: Quran.com & Tanzil.\n• Vertaling: Sofian Siregar.',
      'sup_title': 'Waardering & Ontwikkeling', 'sup_desc': 'Gebouwd om licht, comfortabel en reclamevrij te blijven. Uw vrijwillige waardering ondersteunt het systeemonderhoud en activeert de Gouden Kaart.',
      'sup_adfree_title': 'Voor Altijd Reclamevrij Activeren', 'sup_adfree_desc': 'Kies een gewenst bedrag om de Gouden Kaart te activeren en alle advertenties permanent te verwijderen.',
      'sup_t1': 'Startsteun', 'sup_t2': 'Volledige Steun', 'sup_t3': 'Ontwikkelpartner', 'sup_again': 'Opnieuw Waardering Sturen',
      'sup_gold_msg': 'Bedankt dat u deel uitmaakt van onze ontwikkelingsreis. Uw Gouden Kaart is permanent actief.',
      'corr_title': 'Tekstcorrectie & Contact', 'corr_desc': 'Als u een fout in de tekst of vertaling opmerkt, neem dan contact op via onze officiële e-mail:',
      'notif_title': 'Gebedstijd', 'notif_body': 'Het is tijd voor het gebed.',
      'next_surah_btn': 'Verder naar volgende soera', 'jump_to': 'Ga naar', 'speed': 'Snelheid', 'repeat': 'Herhalen', 'limit': 'Limiet',
    },
    'it': {
      'app_title': 'Corano Digitale', 'tab_quran': 'Corano', 'tab_prayer': 'Preghiera', 'tab_playlist': 'Liste', 'tab_qibla': 'Qibla', 'tab_bookmark': 'Segnalibri',
      'last_read': 'Ultima lettura', 'continue_read': 'Continua', 'search_hint': 'Cerca sura (es. Kahf, 18)...',
      'surah': 'Sura', 'juz': 'Juz', 'page': 'Pagina', 'verses': 'Versetti', 'next_prayer': 'Prossima', 'city': 'Città',
      'test_adhan': 'Prova Adhan', 'test_notif': 'Prova Avviso', 'stop': 'Stop', 'ongoing': 'Ora', 'passed': 'Passata',
      'ago': 'fa', 'left': 'rimanenti', 'hour_short': 'h', 'min_short': 'min',
      'p_imsak': 'Imsak', 'p_subuh': 'Fajr', 'p_terbit': 'Alba', 'p_dzuhur': 'Dhuhr', 'p_ashar': 'Asr', 'p_maghrib': 'Maghrib', 'p_isya': 'Isha',
      'mode_adzan': 'Adhan', 'mode_alarm': 'Sveglia', 'mode_silent': 'Silenzioso', 'mode_off': 'Spento',
      'qibla_header': 'Bussola della Qibla', 'qibla_angle': 'Angolo Qibla', 'device_heading': 'Direzione', 'kaaba_dist': 'Alla Kaaba',
      'qibla_tip': 'Tieni il telefono lontano da metalli o magneti per maggiore precisione.',
      'playlist_sub': 'Recitazioni Selezionate', 'playlist_title': 'Playlist Audio del Corano', 'playlist_desc': 'Ripeti o crea la tua playlist', 'create_btn': '+ Crea',
      'pl_1_t': 'Versetti di Protezione e Ruqyah', 'pl_1_s': '6 brani • Al-Fatihah, Ayat Kursi, 3 Qul',
      'pl_2_t': 'Sunnah del Venerdì e Prima di Dormire', 'pl_2_s': '2 brani • Al-Kahf (1-10) e Al-Mulk',
      'pl_3_t': 'Benedizioni del Mattino', 'pl_3_s': "2 brani • Al-Waqi'ah e Ar-Rahman",
      'pl_4_t': "Memorizzazione Juz 'Amma", 'pl_4_s': '6 brani • Da Ad-Dhuha a Al-Kautsar',
      'reading_settings': 'Impostazioni Lettura e Audio', 'arabic_size': 'Dimensione Testo Arabo', 'rasm_type': 'Scrittura (Rasm)', 'reciter': 'Recitatore',
      'tajwid_color': 'Tajwid Colorato', 'tajwid_guide': 'Guida alle Regole Tajwid', 'show_latin': 'Mostra Traslitterazione', 'show_translation': 'Mostra Traduzione',
      'app_language': "Lingua dell'app", 'close': 'Chiudi', 'cancel': 'Annulla', 'exit_title': "Uscire dall'app?", 'exit_body': 'Vuoi davvero uscire da Corano Digitale?', 'exit_btn': 'Esci',
      'search_title': 'Cerca nel Corano', 'search_by': 'Cerca per:', 'cat_all': 'Tutto', 'cat_surah': 'Sura e Versetto', 'cat_trans': 'Traduzione', 'cat_latin': 'Traslitterazione', 'cat_arab': 'Testo Arabo',
      'search_empty': 'Seleziona una categoria sopra e inserisci la parola chiave.',
      'info_title': 'Info e Guida',
      'info_2_t': 'Guida Rapida', 'info_2_b': '• Tocca un versetto per aggiungerlo ai segnalibri.\n• Scarica una sura per ascoltarla offline.',
      'info_3_t': 'Fonti Verificate', 'info_3_b': '• Testo: Quran.com & Tanzil.\n• Traduzione: Hamza Roberto Piccardo.',
      'sup_title': 'Apprezzamento e Sviluppo', 'sup_desc': 'Progettata per restare leggera, comoda e senza pubblicità. Il tuo apprezzamento volontario supporta la manutenzione e attiva la Carta Oro.',
      'sup_adfree_title': 'Attiva Senza Pubblicità per Sempre', 'sup_adfree_desc': 'Scegli qualsiasi livello di apprezzamento per attivare la Carta Oro e rimuovere tutti gli annunci per sempre.',
      'sup_t1': 'Supporto Iniziale', 'sup_t2': 'Supporto Completo', 'sup_t3': 'Partner Sviluppo', 'sup_again': 'Invia di Nuovo Apprezzamento',
      'sup_gold_msg': 'Grazie per far parte del nostro percorso di sviluppo. Lo stato Carta Oro è attivo permanentemente.',
      'corr_title': 'Correzione Testo e Contatti', 'corr_desc': 'Se noti errori nel testo o nella traduzione, contattaci alla nostra email ufficiale:',
      'notif_title': 'Ora di Preghiera', 'notif_body': "È l'ora della preghiera.",
      'next_surah_btn': 'Continua alla Sura Successiva', 'jump_to': 'Vai a', 'speed': 'Velocità', 'repeat': 'Ripeti', 'limit': 'Limite',
    },
    'pt': {
      'app_title': 'Alcorão Digital', 'tab_quran': 'Alcorão', 'tab_prayer': 'Oração', 'tab_playlist': 'Listas', 'tab_qibla': 'Qibla', 'tab_bookmark': 'Favoritos',
      'last_read': 'Última leitura', 'continue_read': 'Continuar', 'search_hint': 'Buscar surata (ex. Kahf, 18)...',
      'surah': 'Surata', 'juz': 'Juz', 'page': 'Página', 'verses': 'Versículos', 'next_prayer': 'Próxima', 'city': 'Cidade',
      'test_adhan': 'Testar Adhan', 'test_notif': 'Testar Alerta', 'stop': 'Parar', 'ongoing': 'Agora', 'passed': 'Passou',
      'ago': 'atrás', 'left': 'restantes', 'hour_short': 'h', 'min_short': 'min',
      'p_imsak': 'Imsak', 'p_subuh': 'Fajr', 'p_terbit': 'Nascer do Sol', 'p_dzuhur': 'Dhuhr', 'p_ashar': 'Asr', 'p_maghrib': 'Maghrib', 'p_isya': 'Isha',
      'mode_adzan': 'Adhan', 'mode_alarm': 'Alarme', 'mode_silent': 'Silencioso', 'mode_off': 'Desligado',
      'qibla_header': 'Bússola da Qibla', 'qibla_angle': 'Ângulo Qibla', 'device_heading': 'Direção', 'kaaba_dist': 'Para Caaba',
      'qibla_tip': 'Mantenha o celular longe de metais ou ímãs para maior precisão.',
      'playlist_sub': 'Recitações Selecionadas', 'playlist_title': 'Listas de Áudio do Alcorão', 'playlist_desc': 'Repetição ou lista personalizada', 'create_btn': '+ Criar',
      'pl_1_t': 'Versículos de Proteção e Ruqyah', 'pl_1_s': '6 trechos • Al-Fatihah, Ayat Kursi, 3 Quls',
      'pl_2_t': 'Sunnah de Sexta à Noite e Antes de Dormir', 'pl_2_s': '2 trechos • Al-Kahf (1-10) e Al-Mulk',
      'pl_3_t': 'Bênçãos da Manhã', 'pl_3_s': "2 trechos • Al-Waqi'ah e Ar-Rahman",
      'pl_4_t': "Memorização Juz 'Amma", 'pl_4_s': '6 trechos • Ad-Dhuha até Al-Kautsar',
      'reading_settings': 'Configurações de Leitura e Áudio', 'arabic_size': 'Tamanho Texto Árabe', 'rasm_type': 'Escrita (Rasm)', 'reciter': 'Recitador',
      'tajwid_color': 'Tajwid Colorido', 'tajwid_guide': 'Guia de Regras Tajwid', 'show_latin': 'Mostrar Transliteração', 'show_translation': 'Mostrar Tradução',
      'app_language': 'Idioma do App', 'close': 'Fechar', 'cancel': 'Cancelar', 'exit_title': 'Sair do aplicativo?', 'exit_body': 'Deseja realmente sair do Alcorão Digital?', 'exit_btn': 'Sair',
      'search_title': 'Pesquisar no Alcorão', 'search_by': 'Pesquisar por:', 'cat_all': 'Tudo', 'cat_surah': 'Surata e Versículo', 'cat_trans': 'Tradução', 'cat_latin': 'Transliteração', 'cat_arab': 'Texto Árabe',
      'search_empty': 'Selecione uma categoria acima e digite sua busca.',
      'info_title': 'Informações e Guia',
      'info_2_t': 'Guia Rápido', 'info_2_b': '• Toque em um versículo para salvar.\n• Baixe uma surata para ouvir offline.',
      'info_3_t': 'Fontes Verificadas', 'info_3_b': '• Texto: Quran.com & Tanzil.\n• Tradução: Samir El-Hayek.',
      'sup_title': 'Apreciação e Desenvolvimento', 'sup_desc': 'Criado para permanecer leve, confortável e sem anúncios. Sua apreciação voluntária apoia a manutenção do sistema e ativa o Cartão Ouro.',
      'sup_adfree_title': 'Ativar Sem Anúncios para Sempre', 'sup_adfree_desc': 'Escolha qualquer nível de apreciação para ativar o Cartão Ouro e remover todos os anúncios para sempre.',
      'sup_t1': 'Apoio Inicial', 'sup_t2': 'Apoio Total', 'sup_t3': 'Parceiro', 'sup_again': 'Enviar Apreciação Novamente',
      'sup_gold_msg': 'Obrigado por fazer parte da nossa jornada de desenvolvimento. Seu status Cartão Ouro está ativo permanentemente.',
      'corr_title': 'Correção de Texto e Contato', 'corr_desc': 'Se encontrar algum erro no texto ou tradução, entre em contato pelo nosso e-mail oficial:',
      'notif_title': 'Hora da Oração', 'notif_body': 'Chegou a hora da oração.',
      'next_surah_btn': 'Continuar para Próxima Surata', 'jump_to': 'Ir para', 'speed': 'Velocidade', 'repeat': 'Repetir', 'limit': 'Limite',
    },
  };
}

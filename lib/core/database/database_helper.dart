import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/quran_models.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('quran_kemenag.sqlite');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    final exists = await databaseExists(path);
    if (!exists) {
      await Directory(dirname(path)).create(recursive: true);
      final data = await rootBundle.load('assets/db/$filePath');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await File(path).writeAsBytes(bytes, flush: true);
    }

    return await openDatabase(path, readOnly: true);
  }

  Future<List<Surah>> getAllSurahs() async {
    if (kIsWeb) {
      return _webPreviewSurahs;
    }
    final db = await instance.database;
    final result = await db.query('surahs', orderBy: 'id ASC');
    return result.map((json) => Surah.fromMap(json)).toList();
  }

  Future<List<Verse>> getVersesBySurah(int surahId) async {
    if (kIsWeb) {
      return _webPreviewVerses.where((v) => v.surahId == surahId).toList();
    }
    final db = await instance.database;
    final result = await db.query(
      'verses',
      where: 'surah_id = ?',
      whereArgs: [surahId],
      orderBy: 'verse_number ASC',
    );
    return result.map((json) => Verse.fromMap(json)).toList();
  }

  Future<List<Verse>> searchVerses(String keyword) async {
    if (kIsWeb) {
      return _webPreviewVerses
          .where((v) => v.translationId.toLowerCase().contains(keyword.toLowerCase()))
          .toList();
    }
    final db = await instance.database;
    final result = await db.query(
      'verses',
      where: 'translation_id LIKE ?',
      whereArgs: ['%$keyword%'],
      limit: 50,
    );
    return result.map((json) => Verse.fromMap(json)).toList();
  }

  static final List<Surah> _webPreviewSurahs = [
    Surah(id: 1, nameArabic: 'الفاتحة', nameLatin: 'Al-Fatihah', translationId: 'Pembukaan', revelationPlace: 'Mekah', totalVerses: 7),
    Surah(id: 112, nameArabic: 'الإخلاص', nameLatin: 'Al-Ikhlas', translationId: 'Ikhlas', revelationPlace: 'Mekah', totalVerses: 4),
    Surah(id: 113, nameArabic: 'الفلق', nameLatin: 'Al-Falaq', translationId: 'Waktu Subuh', revelationPlace: 'Mekah', totalVerses: 5),
    Surah(id: 114, nameArabic: 'الناس', nameLatin: 'An-Nas', translationId: 'Manusia', revelationPlace: 'Mekah', totalVerses: 6),
  ];

  static final List<Verse> _webPreviewVerses = [
    Verse(id: 1, surahId: 1, verseNumber: 1, juz: 1, page: 1, textUthmani: 'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ', translationId: 'Dengan nama Allah Yang Maha Pengasih, Maha Penyayang.'),
    Verse(id: 2, surahId: 1, verseNumber: 2, juz: 1, page: 1, textUthmani: 'اَلْحَمْدُ لِلّٰهِ رَبِّ الْعٰلَمِيْنَۙ', translationId: 'Segala puji bagi Allah, Tuhan seluruh alam,'),
    Verse(id: 3, surahId: 1, verseNumber: 3, juz: 1, page: 1, textUthmani: 'الرَّحْمٰنِ الرَّحِيْمِۙ', translationId: 'Yang Maha Pengasih, Maha Penyayang,'),
    Verse(id: 4, surahId: 1, verseNumber: 4, juz: 1, page: 1, textUthmani: 'مٰلِكِ يَوْمِ الدِّيْنِۗ', translationId: 'Pemilik hari pembalasan.'),
    Verse(id: 5, surahId: 1, verseNumber: 5, juz: 1, page: 1, textUthmani: 'اِيَّاكَ نَعْبُدُ وَاِيَّاكَ نَسْتَعِيْنُۗ', translationId: 'Hanya kepada Engkaulah kami menyembah dan hanya kepada Engkaulah kami mohon pertolongan.'),
    Verse(id: 6, surahId: 1, verseNumber: 6, juz: 1, page: 1, textUthmani: 'اِهْدِنَا الصِّرَاطَ الْمُسْتَقِيْمَۙ', translationId: 'Tunjukilah kami jalan yang lurus,'),
    Verse(id: 7, surahId: 1, verseNumber: 7, juz: 1, page: 1, textUthmani: 'صِرَاطَ الَّذِيْنَ اَنْعَمْتَ عَلَيْهِمْ ەۙ غَيْرِ الْمَغْضُوْبِ عَلَيْهِمْ وَلَا الضَّاۤلِّيْنَ', translationId: '(yaitu) jalan orang-orang yang telah Engkau beri nikmat kepadanya; bukan (jalan) mereka yang dimurkai, dan bukan (pula jalan) mereka yang sesat.'),
    Verse(id: 8, surahId: 112, verseNumber: 1, juz: 30, page: 604, textUthmani: 'قُلْ هُوَ اللّٰهُ اَحَدٌۚ', translationId: 'Katakanlah (Muhammad), "Dialah Allah, Yang Maha Esa.'),
    Verse(id: 9, surahId: 112, verseNumber: 2, juz: 30, page: 604, textUthmani: 'اَللّٰهُ الصَّمَدُۚ', translationId: 'Allah tempat meminta segala sesuatu.'),
    Verse(id: 10, surahId: 112, verseNumber: 3, juz: 30, page: 604, textUthmani: 'لَمْ يَلِدْ وَلَمْ يُوْلَدْۙ', translationId: '(Allah) tidak beranak dan tidak pula diperanakkan.'),
    Verse(id: 11, surahId: 112, verseNumber: 4, juz: 30, page: 604, textUthmani: 'وَلَمْ يَكُنْ لَّهٗ كُفُوًا اَحَدٌ', translationId: 'Dan tidak ada sesuatu yang setara dengan Dia."'),
  ];
}

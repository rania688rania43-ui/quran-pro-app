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
    _database = await _initDB('quran_kemenag_v2.sqlite');
    return _database!;
  }

  Future<Database> _initDB(String targetFileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, targetFileName);

    final exists = await databaseExists(path);
    if (!exists) {
      await Directory(dirname(path)).create(recursive: true);
      final data = await rootBundle.load('assets/db/quran_kemenag.sqlite');
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      await File(path).writeAsBytes(bytes, flush: true);
    }

    return await openDatabase(path, readOnly: true);
  }

  Future<List<Surah>> getAllSurahs() async {
    if (kIsWeb) return _webPreviewSurahs;
    final db = await instance.database;
    final result = await db.query('surahs', orderBy: 'id ASC');
    return result.map((json) => Surah.fromMap(json)).toList();
  }

  Future<List<Verse>> getVersesBySurah(int surahId) async {
    if (kIsWeb) return _webPreviewVerses.where((v) => v.surahId == surahId).toList();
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
    if (kIsWeb) return [];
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
  ];

  static final List<Verse> _webPreviewVerses = [
    Verse(id: 1, surahId: 1, verseNumber: 1, juz: 1, page: 1, textUthmani: 'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ', translationId: 'Dengan nama Allah Yang Maha Pengasih, Maha Penyayang.'),
  ];
}
import 'package:flutter/material.dart';

class QuranTheme {
  static final ThemeData lightTheme = ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFFAF6EE),
    primaryColor: const Color(0xFF1E5641),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF1E5641),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
  );

  static final ThemeData sepiaTheme = ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFF3E9D2),
    primaryColor: const Color(0xFF5D4037),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF4E342E),
      foregroundColor: Colors.white,
      elevation: 0,
    ),
  );

  static final ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF121212),
    primaryColor: const Color(0xFF4CAF50),
    appBarTheme: const AppBarTheme(
      backgroundColor: Color(0xFF1B1B1B),
      foregroundColor: Color(0xFFE0E0E0),
      elevation: 0,
    ),
  );
}

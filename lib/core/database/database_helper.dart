import 'dart:io';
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

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);

    // Cek apakah database sudah pernah disalin ke HP pengguna
    final exists = await databaseExists(path);
    if (!exists) {
      try {
        await Directory(dirname(path)).create(recursive: true);
        // Salin database bawaan dari folder assets/db/
        ByteData data = await rootBundle.load(join('assets/db', fileName));
        List<int> bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        await File(path).writeAsBytes(bytes, flush: true);
      } catch (_) {
        // Fallback: buat tabel dasar jika file aset belum dimasukkan
        return await openDatabase(
          path,
          version: 1,
          onCreate: _createFallbackTables,
        );
      }
    }
    return await openDatabase(path, version: 1);
  }

  Future<void> _createFallbackTables(Database db, int version) async {
    await db.execute('''
      CREATE TABLE surahs (
        id INTEGER PRIMARY KEY,
        name_arabic TEXT NOT NULL,
        name_latin TEXT NOT NULL,
        translation_id TEXT,
        revelation_place TEXT,
        total_verses INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE verses (
        id INTEGER PRIMARY KEY,
        surah_id INTEGER NOT NULL,
        verse_number INTEGER NOT NULL,
        juz INTEGER,
        page INTEGER,
        text_uthmani TEXT NOT NULL,
        translation_id TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE bookmarks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        surah_id INTEGER NOT NULL,
        verse_number INTEGER NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  // Ambil daftar semua surat (1 - 114)
  Future<List<Surah>> getAllSurahs() async {
    final db = await instance.database;
    final result = await db.query('surahs', orderBy: 'id ASC');
    return result.map((json) => Surah.fromMap(json)).toList();
  }

  // Ambil seluruh ayat berdasarkan nomor surat
  Future<List<Verse>> getVersesBySurah(int surahId) async {
    final db = await instance.database;
    final result = await db.query(
      'verses',
      where: 'surah_id = ?',
      whereArgs: [surahId],
      orderBy: 'verse_number ASC',
    );
    return result.map((json) => Verse.fromMap(json)).toList();
  }

  // Pencarian cepat berdasarkan kata kunci terjemahan
  Future<List<Verse>> searchVerses(String keyword) async {
    final db = await instance.database;
    final result = await db.query(
      'verses',
      where: 'translation_id LIKE ?',
      whereArgs: ['%$keyword%'],
      limit: 50,
    );
    return result.map((json) => Verse.fromMap(json)).toList();
  }
}

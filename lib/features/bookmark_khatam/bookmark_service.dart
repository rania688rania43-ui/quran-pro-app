import 'package:shared_preferences/shared_preferences.dart';

class BookmarkService {
  static const String _lastSurahIdKey = 'last_surah_id';
  static const String _lastSurahNameKey = 'last_surah_name';
  static const String _lastVerseKey = 'last_verse_number';
  static const String _bookmarksKey = 'saved_bookmarks';

  // Simpan posisi Terakhir Dibaca (Last Read)
  static Future<void> saveLastRead({
    required int surahId,
    required String surahName,
    required int verseNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastSurahIdKey, surahId);
    await prefs.setString(_lastSurahNameKey, surahName);
    await prefs.setInt(_lastVerseKey, verseNumber);
  }

  // Ambil data Terakhir Dibaca
  static Future<Map<String, dynamic>> getLastRead() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'surahId': prefs.getInt(_lastSurahIdKey) ?? 1,
      'surahName': prefs.getString(_lastSurahNameKey) ?? 'Al-Fatihah',
      'verseNumber': prefs.getInt(_lastVerseKey) ?? 1,
    };
  }

  // Tambah atau hapus Bookmark ayat (format: "surahId:verseNumber")
  static Future<bool> toggleBookmark(int surahId, int verseNumber) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_bookmarksKey) ?? [];
    final key = '$surahId:$verseNumber';

    if (list.contains(key)) {
      list.remove(key);
      await prefs.setStringList(_bookmarksKey, list);
      return false;
    } else {
      list.add(key);
      await prefs.setStringList(_bookmarksKey, list);
      return true;
    }
  }

  // Cek apakah ayat sudah di-bookmark
  static Future<List<String>> getAllBookmarks() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_bookmarksKey) ?? [];
  }
}

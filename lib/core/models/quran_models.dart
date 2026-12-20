class Surah {
  final int id;
  final String nameArabic;
  final String nameLatin;
  final String translationId;
  final String revelationPlace;
  final int totalVerses;

  Surah({
    required this.id,
    required this.nameArabic,
    required this.nameLatin,
    required this.translationId,
    required this.revelationPlace,
    required this.totalVerses,
  });

  factory Surah.fromMap(Map<String, dynamic> map) => Surah(
        id: map['id'] ?? 1,
        nameArabic: map['name_arabic'] ?? '',
        nameLatin: map['name_latin'] ?? '',
        translationId: map['translation_id'] ?? '',
        revelationPlace: map['revelation_place'] ?? 'Mekah',
        totalVerses: map['total_verses'] ?? 0,
      );
}

class Verse {
  final int id;
  final int surahId;
  final int verseNumber;
  final int juz;
  final int page;
  final String textUthmani;
  final String textIndopak;
  final String textTajweed;
  final String transliteration;
  final String transliterationId;
  final String translationId;

  Verse({
    required this.id,
    required this.surahId,
    required this.verseNumber,
    required this.juz,
    required this.page,
    required this.textUthmani,
    this.textIndopak = '',
    this.textTajweed = '',
    this.transliteration = '',
    this.transliterationId = '',
    required this.translationId,
  });

  factory Verse.fromMap(Map<String, dynamic> map) {
    final uthmani = map['text_uthmani'] ?? '';
    final intlLatin = map['transliteration'] ?? '';
    final idLatin = (map['transliteration_id'] != null && map['transliteration_id'].toString().trim().isNotEmpty)
        ? map['transliteration_id'].toString()
        : intlLatin;
    return Verse(
      id: map['id'] ?? 0,
      surahId: map['surah_id'] ?? 1,
      verseNumber: map['verse_number'] ?? 1,
      juz: map['juz'] ?? 1,
      page: map['page'] ?? 1,
      textUthmani: uthmani,
      textIndopak: (map['text_indopak'] != null && map['text_indopak'].toString().isNotEmpty) ? map['text_indopak'] : uthmani,
      textTajweed: (map['text_tajweed'] != null && map['text_tajweed'].toString().isNotEmpty) ? map['text_tajweed'] : uthmani,
      transliteration: intlLatin,
      transliterationId: idLatin,
      translationId: map['translation_id'] ?? '',
    );
  }
}

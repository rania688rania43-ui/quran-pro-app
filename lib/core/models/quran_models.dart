class Surah {
  final int id;
  final String nameArabic;
  final String nameLatin;
  final String translationId;
  final String revelationPlace;
  final int totalVerses;

  const Surah({
    required this.id,
    required this.nameArabic,
    required this.nameLatin,
    required this.translationId,
    required this.revelationPlace,
    required this.totalVerses,
  });

  factory Surah.fromMap(Map<String, dynamic> map) {
    return Surah(
      id: map['id'] as int,
      nameArabic: map['name_arabic'] as String,
      nameLatin: map['name_latin'] as String,
      translationId: map['translation_id'] as String? ?? '',
      revelationPlace: map['revelation_place'] as String? ?? 'Mekah',
      totalVerses: map['total_verses'] as int,
    );
  }
}

class Verse {
  final int id;
  final int surahId;
  final int verseNumber;
  final int juz;
  final int page;
  final String textUthmani;
  final String translationId;

  const Verse({
    required this.id,
    required this.surahId,
    required this.verseNumber,
    required this.juz,
    required this.page,
    required this.textUthmani,
    required this.translationId,
  });

  factory Verse.fromMap(Map<String, dynamic> map) {
    return Verse(
      id: map['id'] as int,
      surahId: map['surah_id'] as int,
      verseNumber: map['verse_number'] as int,
      juz: map['juz'] as int? ?? 1,
      page: map['page'] as int? ?? 1,
      textUthmani: map['text_uthmani'] as String,
      translationId: map['translation_id'] as String,
    );
  }
}

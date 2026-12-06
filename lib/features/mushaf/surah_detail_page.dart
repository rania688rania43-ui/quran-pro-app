import 'package:flutter/material.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';

class SurahDetailPage extends StatefulWidget {
  final Surah surah;
  const SurahDetailPage({super.key, required this.surah});

  @override
  State<SurahDetailPage> createState() => _SurahDetailPageState();
}

class _SurahDetailPageState extends State<SurahDetailPage> {
  late Future<List<Verse>> _versesFuture;
  double _arabicFontSize = 28.0;

  @override
  void initState() {
    super.initState();
    _versesFuture = DatabaseHelper.instance.getVersesBySurah(widget.surah.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.surah.nameLatin,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            Text(
              '${widget.surah.translationId} • ${widget.surah.totalVerses} Ayat',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.text_decrease),
            tooltip: 'Perkecil Huruf',
            onPressed: () {
              if (_arabicFontSize > 20) {
                setState(() => _arabicFontSize -= 2);
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.text_increase),
            tooltip: 'Perbesar Huruf',
            onPressed: () {
              if (_arabicFontSize < 42) {
                setState(() => _arabicFontSize += 2);
              }
            },
          ),
        ],
      ),
      body: FutureBuilder<List<Verse>>(
        future: _versesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // Contoh ayat Al-Fatihah jika database SQLite belum dimasukkan
          final verses = (snapshot.data == null || snapshot.data!.isEmpty)
              ? [
                  const Verse(
                    id: 1,
                    surahId: 1,
                    verseNumber: 1,
                    juz: 1,
                    page: 1,
                    textUthmani: 'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
                    translationId: 'Dengan nama Allah Yang Maha Pengasih, Maha Penyayang.',
                  ),
                  const Verse(
                    id: 2,
                    surahId: 1,
                    verseNumber: 2,
                    juz: 1,
                    page: 1,
                    textUthmani: 'اَلْحَمْدُ لِلّٰهِ رَبِّ الْعٰلَمِيْنَۙ',
                    translationId: 'Segala puji bagi Allah, Tuhan seluruh alam,',
                  ),
                ]
              : snapshot.data!;

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: verses.length,
            separatorBuilder: (_, __) => const Divider(height: 32),
            itemBuilder: (context, index) {
              final verse = verses[index];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Nomor Ayat & Tombol Aksi
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundColor: const Color(0xFF1B5E20).withOpacity(0.12),
                        child: Text(
                          '${verse.verseNumber}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1B5E20),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.play_circle_outline, size: 22),
                            onPressed: () {},
                          ),
                          IconButton(
                            icon: const Icon(Icons.bookmark_border, size: 22),
                            onPressed: () {},
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Teks Arab Rata Kanan
                  Text(
                    verse.textUthmani,
                    textAlign: TextAlign.right,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: 'LPMQ',
                      fontSize: _arabicFontSize,
                      height: 2.0,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Terjemahan Bahasa Indonesia
                  Text(
                    verse.translationId,
                    style: const TextStyle(fontSize: 15, height: 1.5),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../audio_player/audio_service.dart';
import '../bookmark_khatam/bookmark_service.dart';

class SurahDetailPage extends StatefulWidget {
  final Surah surah;
  const SurahDetailPage({super.key, required this.surah});

  @override
  State<SurahDetailPage> createState() => _SurahDetailPageState();
}

class _SurahDetailPageState extends State<SurahDetailPage> {
  late Future<List<Verse>> _versesFuture;
  double _arabicFontSize = 28.0;
  int? _playingVerseNumber;
  List<String> _savedBookmarks = [];

  @override
  void initState() {
    super.initState();
    _versesFuture = DatabaseHelper.instance.getVersesBySurah(widget.surah.id);
    _loadBookmarks();
  }

  Future<void> _loadBookmarks() async {
    final list = await BookmarkService.getAllBookmarks();
    if (mounted) {
      setState(() => _savedBookmarks = list);
    }
  }

  @override
  void dispose() {
    QuranAudioService.instance.stop();
    super.dispose();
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

          final verses = snapshot.data ?? [];
          if (verses.isEmpty) {
            return const Center(child: Text('Ayat tidak ditemukan.'));
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: verses.length,
            separatorBuilder: (_, __) => const Divider(height: 32),
            itemBuilder: (context, index) {
              final verse = verses[index];
              final isPlaying = _playingVerseNumber == verse.verseNumber;
              final isBookmarked = _savedBookmarks.contains(
                '${widget.surah.id}:${verse.verseNumber}',
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                            icon: Icon(
                              isPlaying ? Icons.stop_circle : Icons.play_circle_outline,
                              size: 24,
                              color: isPlaying ? const Color(0xFF1B5E20) : null,
                            ),
                            tooltip: isPlaying ? 'Hentikan' : 'Putar Murottal',
                            onPressed: () async {
                              if (isPlaying) {
                                await QuranAudioService.instance.stop();
                                setState(() => _playingVerseNumber = null);
                              } else {
                                setState(() => _playingVerseNumber = verse.verseNumber);
                                await QuranAudioService.instance.playVerse(
                                  widget.surah.id,
                                  verse.verseNumber,
                                );
                              }
                            },
                          ),
                          IconButton(
                            icon: Icon(
                              isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                              size: 24,
                              color: isBookmarked ? const Color(0xFFC59B27) : null,
                            ),
                            tooltip: 'Simpan Ayat & Tandai Terakhir Baca',
                            onPressed: () async {
                              await BookmarkService.toggleBookmark(
                                widget.surah.id,
                                verse.verseNumber,
                              );
                              await BookmarkService.saveLastRead(
                                surahId: widget.surah.id,
                                surahName: widget.surah.nameLatin,
                                verseNumber: verse.verseNumber,
                              );
                              await _loadBookmarks();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'QS. ${widget.surah.nameLatin} : ${verse.verseNumber} disimpan',
                                    ),
                                    duration: const Duration(seconds: 1),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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

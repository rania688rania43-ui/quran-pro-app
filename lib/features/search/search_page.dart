import 'package:flutter/material.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../mushaf/surah_detail_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _ctrl = TextEditingController();
  List<Surah> _allSurahs = [];
  List<Map<String, dynamic>> _results = [];
  bool _isSearching = false;
  String _lastQuery = '';

  static const List<Map<String, String>> _quickTopics = [
    {'label': 'Ayat Kursi', 'query': '2:255'},
    {'label': 'Sabar', 'query': 'sabar'},
    {'label': 'Rezeki', 'query': 'rezeki'},
    {'label': 'Orang Tua', 'query': 'kedua orang tua'},
    {'label': 'Syukur', 'query': 'bersyukur'},
    {'label': 'Al-Kahfi : 10', 'query': 'alkahfi 10'},
  ];

  @override
  void initState() {
    super.initState();
    _initSurahs();
  }

  Future<void> _initSurahs() async {
    final list = await DatabaseHelper.instance.getAllSurahs();
    if (mounted) setState(() => _allSurahs = list);
  }

  String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  String _stripArabicDiacritics(String s) =>
      s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '').replaceAll('ٱ', 'ا');

  String _cleanTranslation(String text) => text
      .replaceAll(RegExp(r'(?<=[a-zA-Z\)\!\?\.,”"])\d+\)?'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();

  Future<void> _runSmartSearch(String raw) async {
    final q = raw.trim();
    setState(() {
      _lastQuery = q;
      _isSearching = q.isNotEmpty;
    });
    if (q.isEmpty) {
      setState(() {
        _results = [];
        _isSearching = false;
      });
      return;
    }

    if (_allSurahs.isEmpty) {
      _allSurahs = await DatabaseHelper.instance.getAllSurahs();
    }

    final found = <Map<String, dynamic>>[];

    final numColonMatch = RegExp(r'^(\d{1,3})\s*[:\.\-\s]\s*(\d{1,3})$').firstMatch(q);
    if (numColonMatch != null) {
      final sId = int.tryParse(numColonMatch.group(1)!) ?? 0;
      final vNum = int.tryParse(numColonMatch.group(2)!) ?? 0;
      if (sId >= 1 && sId <= 114 && vNum >= 1) {
        final verses = await DatabaseHelper.instance.getVersesBySurah(sId);
        final matchV = verses.where((v) => v.verseNumber == vNum).toList();
        if (matchV.isNotEmpty) {
          final surah = _allSurahs.firstWhere((s) => s.id == sId);
          found.add({'surah': surah, 'verse': matchV.first});
        }
      }
    }

    final nameVerseMatch = RegExp(r"^([a-zA-Z\-\s']+)\s*[:\s]\s*(\d{1,3})$").firstMatch(q);
    if (found.isEmpty && nameVerseMatch != null) {
      final sNorm = _norm(nameVerseMatch.group(1)!);
      final vNum = int.tryParse(nameVerseMatch.group(2)!) ?? 0;
      if (sNorm.isNotEmpty && vNum >= 1) {
        final matchedSurahs = _allSurahs.where((s) => _norm(s.nameLatin).contains(sNorm));
        for (final s in matchedSurahs) {
          final verses = await DatabaseHelper.instance.getVersesBySurah(s.id);
          final matchV = verses.where((v) => v.verseNumber == vNum).toList();
          if (matchV.isNotEmpty) found.add({'surah': s, 'verse': matchV.first});
        }
      }
    }
    if (found.isEmpty) {
      final isArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(q);
      final cleanArabicQ = _stripArabicDiacritics(q);
      final words = q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

      for (final s in _allSurahs) {
        if (found.length >= 60) break;
        final verses = await DatabaseHelper.instance.getVersesBySurah(s.id);
        for (final v in verses) {
          if (found.length >= 60) break;
          if (isArabic) {
            if (_stripArabicDiacritics(v.textUthmani).contains(cleanArabicQ)) {
              found.add({'surah': s, 'verse': v});
            }
          } else {
            final transLower = _cleanTranslation(v.translationId).toLowerCase();
            final latinNorm = _norm(v.transliteration);
            final qNorm = _norm(q);
            final allWordsMatch = words.every((w) => transLower.contains(w));
            final latinMatch = qNorm.length >= 4 && latinNorm.contains(qNorm);
            if (allWordsMatch || latinMatch) {
              found.add({'surah': s, 'verse': v});
            }
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _results = found;
        _isSearching = false;
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E5641),
        foregroundColor: Colors.white,
        title: const Text('Cari Ayat Cerdas', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: _runSmartSearch,
            onChanged: (v) {
              if (v.trim().length >= 3 || RegExp(r'\d').hasMatch(v)) {
                _runSmartSearch(v);
              } else if (v.trim().isEmpty) {
                _runSmartSearch('');
              }
            },
            decoration: InputDecoration(
              hintText: 'Ketik kata arti (sabar), Latin, atau 2:255 / alkahfi 10...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _ctrl.clear();
                        _runSmartSearch('');
                      },
                    )
                  : null,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        if (_lastQuery.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _quickTopics.map((t) => ActionChip(
                label: Text(t['label']!, style: const TextStyle(fontSize: 12)),
                onPressed: () {
                  _ctrl.text = t['query']!;
                  _runSmartSearch(t['query']!);
                },
              )).toList(),
            ),
          ),
        if (_isSearching)
          const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())
        else
          Expanded(
            child: _results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _lastQuery.isEmpty
                            ? 'Cari berdasarkan arti bahasa Indonesia, bacaan Latin, huruf Arab, atau nomor surat & ayat (mis. 2:255).'
                            : 'Tidak ditemukan ayat untuk "$_lastQuery".',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    itemCount: _results.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final surah = _results[index]['surah'] as Surah;
                      final verse = _results[index]['verse'] as Verse;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        title: Row(children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(color: primary.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
                            child: Text('QS. ${surah.nameLatin} : ${verse.verseNumber}', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: primary)),
                          ),
                        ]),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Text(verse.textUthmani, textAlign: TextAlign.right, textDirection: TextDirection.rtl, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'LPMQ', fontSize: 20, height: 1.9)),
                            const SizedBox(height: 6),
                            Text(_cleanTranslation(verse.translationId), maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.45)),
                          ]),
                        ),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SurahDetailPage(surah: surah, initialVerse: verse.verseNumber))),
                      );
                    },
                  ),
          ),
      ]),
    );
  }
}

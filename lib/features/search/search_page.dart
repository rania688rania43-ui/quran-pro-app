import 'package:flutter/material.dart';
import '../../core/database/database_helper.dart';
import '../../core/localization/app_lang.dart';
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
  List<Surah> _matchedSurahs = [];
  List<Map<String, dynamic>> _verseResults = [];
  bool _isSearching = false;
  String _lastQuery = '';

  static const Color _darkGreen = Color(0xFF1E5641);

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
      .replaceAll(RegExp(r'(?<=[a-zA-Z\)\!\?\.,”"])\s*\d+\)?'), '')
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
        _matchedSurahs = [];
        _verseResults = [];
        _isSearching = false;
      });
      return;
    }

    if (_allSurahs.isEmpty) {
      _allSurahs = await DatabaseHelper.instance.getAllSurahs();
    }

    final surahMatches = <Surah>[];
    final verseMatches = <Map<String, dynamic>>[];

    final qNorm = _norm(q);
    for (final s in _allSurahs) {
      final isIdMatch = '${s.id}' == q;
      final isLatinMatch = qNorm.length >= 2 && _norm(s.nameLatin).contains(qNorm);
      final isTransMatch = qNorm.length >= 3 && _norm(s.translationId).contains(qNorm);
      final isArabMatch = s.nameArabic.contains(q);
      if (isIdMatch || isLatinMatch || isTransMatch || isArabMatch) {
        surahMatches.add(s);
      }
    }

    final numColonMatch = RegExp(r'^(\d{1,3})\s*[:\.\-\s]\s*(\d{1,3})$').firstMatch(q);
    if (numColonMatch != null) {
      final sId = int.tryParse(numColonMatch.group(1)!) ?? 0;
      final vNum = int.tryParse(numColonMatch.group(2)!) ?? 0;
      if (sId >= 1 && sId <= 114 && vNum >= 1) {
        final verses = await DatabaseHelper.instance.getVersesBySurah(sId);
        final matchV = verses.where((v) => v.verseNumber == vNum).toList();
        if (matchV.isNotEmpty) {
          final surah = _allSurahs.firstWhere((s) => s.id == sId);
          verseMatches.add({'surah': surah, 'verse': matchV.first});
        }
      }
    }

    final nameVerseMatch = RegExp(r"^([a-zA-Z\-\s']+)\s*[:\s]\s*(\d{1,3})$").firstMatch(q);
    if (verseMatches.isEmpty && nameVerseMatch != null) {
      final sNorm = _norm(nameVerseMatch.group(1)!);
      final vNum = int.tryParse(nameVerseMatch.group(2)!) ?? 0;
      if (sNorm.isNotEmpty && vNum >= 1) {
        final targetSurahs = _allSurahs.where((s) => _norm(s.nameLatin).contains(sNorm));
        for (final s in targetSurahs) {
          final verses = await DatabaseHelper.instance.getVersesBySurah(s.id);
          final matchV = verses.where((v) => v.verseNumber == vNum).toList();
          if (matchV.isNotEmpty) verseMatches.add({'surah': s, 'verse': matchV.first});
        }
      }
    }

    final isArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(q);
    final cleanArabicQ = _stripArabicDiacritics(q);
    final words = q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

    if (q.length >= 2) {
      for (final s in _allSurahs) {
        if (verseMatches.length >= 60) break;
        final verses = await DatabaseHelper.instance.getVersesBySurah(s.id);
        for (final v in verses) {
          if (verseMatches.length >= 60) break;
          final alreadyAdded = verseMatches.any((m) => (m['surah'] as Surah).id == s.id && (m['verse'] as Verse).verseNumber == v.verseNumber);
          if (alreadyAdded) continue;

          if (isArabic) {
            if (_stripArabicDiacritics(v.textUthmani).contains(cleanArabicQ)) {
              verseMatches.add({'surah': s, 'verse': v});
            }
          } else {
            final transLower = _cleanTranslation(v.translationId).toLowerCase();
            final latinNorm = _norm(v.transliteration);
            final allWordsMatch = words.isNotEmpty && words.every((w) => transLower.contains(w));
            final latinMatch = qNorm.length >= 4 && latinNorm.contains(qNorm);
            if (allWordsMatch || latinMatch) {
              verseMatches.add({'surah': s, 'verse': v});
            }
          }
        }
      }
    }

    if (mounted) {
      setState(() {
        _matchedSurahs = surahMatches;
        _verseResults = verseMatches;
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
    final hasAnyResult = _matchedSurahs.isNotEmpty || _verseResults.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        backgroundColor: _darkGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          AppLang.t('search_title'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: _runSmartSearch,
            onChanged: (v) {
              if (v.trim().length >= 2 || RegExp(r'\d').hasMatch(v)) {
                _runSmartSearch(v);
              } else if (v.trim().isEmpty) {
                _runSmartSearch('');
              }
            },
            decoration: InputDecoration(
              hintText: AppLang.t('search_hint'),
              hintStyle: const TextStyle(fontSize: 13.5),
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
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
        if (_isSearching)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (!hasAnyResult)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  _lastQuery.isEmpty ? AppLang.t('search_hint') : '"$_lastQuery" (0)',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
            ),
          )
        else
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
              children: [
                ..._matchedSurahs.map((s) => ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      leading: CircleAvatar(
                        radius: 17,
                        backgroundColor: primary.withOpacity(0.12),
                        child: Text('${s.id}', style: TextStyle(color: primary, fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                      title: Text(s.nameLatin, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      subtitle: Text('${s.revelationPlace.toUpperCase()} • ${s.totalVerses} ${AppLang.t('verses').toUpperCase()}', style: const TextStyle(fontSize: 11)),
                      trailing: Text(s.nameArabic, style: TextStyle(fontFamily: 'LPMQ', fontSize: 19, color: primary)),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SurahDetailPage(surah: s, initialVerse: 1))),
                    )),
                if (_matchedSurahs.isNotEmpty && _verseResults.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(thickness: 1.4),
                  ),
                ..._verseResults.map((item) {
                  final surah = item['surah'] as Surah;
                  final verse = item['verse'] as Verse;
                  return Column(children: [
                    ListTile(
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
                    ),
                    const Divider(height: 1),
                  ]);
                }),
              ],
            ),
          ),
      ]),
    );
  }
}

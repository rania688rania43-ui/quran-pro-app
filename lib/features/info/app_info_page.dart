import 'package:flutter/material.dart';
import '../../core/localization/app_lang.dart';

class AppInfoPage extends StatelessWidget {
  const AppInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    return Scaffold(
      appBar: AppBar(title: Text(AppLang.t('info_title'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _InfoCard(
            title: AppLang.t('info_1_t'),
            primary: primary,
            body: AppLang.t('info_1_b'),
          ),
          _InfoCard(
            title: AppLang.t('info_2_t'),
            primary: primary,
            body: AppLang.t('info_2_b'),
          ),
          _InfoCard(
            title: AppLang.t('info_3_t'),
            primary: primary,
            body: AppLang.t('info_3_b'),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final String body;
  final Color primary;
  const _InfoCard({required this.title, required this.body, required this.primary});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primary)),
            const Divider(height: 18),
            Text(body, style: const TextStyle(fontSize: 13.5, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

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
  List<Map<String, dynamic>> _results = [];
  bool _isSearching = false;
  String _lastQuery = '';
  String _selectedCatKey = 'cat_all';

  static const Color _darkGreen = Color(0xFF1E5641);

  static const List<String> _searchCategoryKeys = [
    'cat_all',
    'cat_surah',
    'cat_trans',
    'cat_latin',
    'cat_arab',
  ];

  static const List<Map<String, String>> _quickTopics = [
    {'label': 'Ayat Kursi (2:255)', 'query': '2:255'},
    {'label': 'Al-Fatihah (1:1)', 'query': '1:1'},
    {'label': 'Al-Kahfi (18:10)', 'query': '18:10'},
    {'label': 'Al-Ikhlas (112:1)', 'query': '112:1'},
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

    if (_selectedCatKey == 'cat_all' || _selectedCatKey == 'cat_surah') {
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

      if (found.isEmpty && _selectedCatKey == 'cat_surah') {
        final sNorm = _norm(q);
        for (final s in _allSurahs) {
          if ('${s.id}' == q || (sNorm.isNotEmpty && _norm(s.nameLatin).contains(sNorm))) {
            final verses = await DatabaseHelper.instance.getVersesBySurah(s.id);
            if (verses.isNotEmpty) {
              found.add({'surah': s, 'verse': verses.first});
            }
          }
        }
      }
    }

    if (found.isEmpty && _selectedCatKey != 'cat_surah') {
      final isArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(q);
      final cleanArabicQ = _stripArabicDiacritics(q);
      final words = q.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      final qNorm = _norm(q);

      for (final s in _allSurahs) {
        if (found.length >= 60) break;
        final verses = await DatabaseHelper.instance.getVersesBySurah(s.id);
        for (final v in verses) {
          if (found.length >= 60) break;

          if (_selectedCatKey == 'cat_arab') {
            if (_stripArabicDiacritics(v.textUthmani).contains(cleanArabicQ)) {
              found.add({'surah': s, 'verse': v});
            }
          } else if (_selectedCatKey == 'cat_trans') {
            final transLower = _cleanTranslation(v.translationId).toLowerCase();
            if (words.every((w) => transLower.contains(w))) {
              found.add({'surah': s, 'verse': v});
            }
          } else if (_selectedCatKey == 'cat_latin') {
            final latinNorm = _norm(v.transliteration);
            if (qNorm.length >= 3 && latinNorm.contains(qNorm)) {
              found.add({'surah': s, 'verse': v});
            }
          } else {
            if (isArabic) {
              if (_stripArabicDiacritics(v.textUthmani).contains(cleanArabicQ)) {
                found.add({'surah': s, 'verse': v});
              }
            } else {
              final transLower = _cleanTranslation(v.translationId).toLowerCase();
              final latinNorm = _norm(v.transliteration);
              final allWordsMatch = words.every((w) => transLower.contains(w));
              final latinMatch = qNorm.length >= 4 && latinNorm.contains(qNorm);
              if (allWordsMatch || latinMatch) {
                found.add({'surah': s, 'verse': v});
              }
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
      body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
              hintText: AppLang.t('search_hint'),
              hintStyle: const TextStyle(fontSize: 13),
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Text(
            AppLang.t('search_by'),
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey[700]),
          ),
        ),
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _searchCategoryKeys.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final catKey = _searchCategoryKeys[index];
              final isSelected = _selectedCatKey == catKey;
              return ChoiceChip(
                label: Text(
                  AppLang.t(catKey),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? Colors.white : Colors.grey[800],
                  ),
                ),
                selected: isSelected,
                selectedColor: _darkGreen,
                backgroundColor: Colors.grey[200],
                showCheckmark: false,
                onSelected: (_) {
                  setState(() => _selectedCatKey = catKey);
                  if (_ctrl.text.trim().isNotEmpty) {
                    _runSmartSearch(_ctrl.text);
                  }
                },
              );
            },
          ),
        ),

        if (_lastQuery.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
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
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else
          Expanded(
            child: _results.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _lastQuery.isEmpty
                            ? AppLang.t('search_empty')
                            : '"$_lastQuery" (0)',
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


import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../audio_player/audio_service.dart';

class SurahDetailPage extends StatefulWidget {
  final Surah surah;

  const SurahDetailPage({super.key, required this.surah});

  @override
  State<SurahDetailPage> createState() => _SurahDetailPageState();
}

class _SurahDetailPageState extends State<SurahDetailPage> {
  List<Verse> _verses = [];
  List<String> _bookmarks = [];
  bool _isLoading = true;
  bool _showTranslation = true;
  double _arabicFontSize = 28.0;

  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _verseKeys = {};

  @override
  void initState() {
    super.initState();
    _loadVerses();
    QuranAudioService.instance.playingVerse.addListener(_onPlayingVerseChanged);
  }

  Future<void> _loadVerses() async {
    final verses = await DatabaseHelper.instance.getVersesBySurah(widget.surah.id);
    final prefs = await SharedPreferences.getInstance();
    for (final v in verses) {
      _verseKeys[v.verseNumber] = GlobalKey();
    }
    setState(() {
      _verses = verses;
      _bookmarks = prefs.getStringList('bookmarks') ?? [];
      _arabicFontSize = prefs.getDouble('arabic_font_size') ?? 28.0;
      _showTranslation = prefs.getBool('show_translation') ?? true;
      _isLoading = false;
    });
  }

  void _onPlayingVerseChanged() {
    if (!mounted) return;
    setState(() {});
    final verseNum = QuranAudioService.instance.playingVerse.value;
    if (verseNum != null && _verseKeys[verseNum]?.currentContext != null) {
      Scrollable.ensureVisible(
        _verseKeys[verseNum]!.currentContext!,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
        alignment: 0.15,
      );
      _saveLastRead(verseNum);
    }
  }

  Future<void> _saveLastRead(int verseNumber) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_surah_id', widget.surah.id);
    await prefs.setString('last_surah_name', widget.surah.nameLatin);
    await prefs.setInt('last_verse_number', verseNumber);
  }

  Future<void> _toggleBookmark(int verseNumber) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${widget.surah.id}:$verseNumber';
    setState(() {
      if (_bookmarks.contains(key)) {
        _bookmarks.remove(key);
      } else {
        _bookmarks.add(key);
      }
    });
    await prefs.setStringList('bookmarks', _bookmarks);
  }

  @override
  void dispose() {
    QuranAudioService.instance.playingVerse.removeListener(_onPlayingVerseChanged);
    _scrollController.dispose();
    super.dispose();
  }

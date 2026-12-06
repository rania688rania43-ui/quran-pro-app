import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../../core/utils/tajwid_helper.dart';
import '../audio_player/audio_service.dart';

class SurahDetailPage extends StatefulWidget {
  final Surah surah;
  final int initialVerse;
  const SurahDetailPage({super.key, required this.surah, this.initialVerse = 1});

  @override
  State<SurahDetailPage> createState() => _SurahDetailPageState();
}

class _SurahDetailPageState extends State<SurahDetailPage> {
  late Surah _currentSurah;
  List<Verse> _verses = [];
  List<String> _bookmarks = [];
  bool _isLoading = true;
  bool _tajwidEnabled = true;
  bool _showTranslation = true;
  bool _showLatin = false;
  bool _isPageMode = false;
  double _arabicFontSize = 28.0;

  int _focusedVerseNumber = 1;
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _verseKeys = {};

  @override
  void initState() {
    super.initState();
    _currentSurah = widget.surah;
    _focusedVerseNumber = widget.initialVerse;
    QuranAudioService.instance.currentSurahId.value = _currentSurah.id;
    QuranAudioService.instance.currentVerse.value = widget.initialVerse;
    _scrollController.addListener(_trackVisibleVerse);
    _loadVerses(_currentSurah, targetVerse: widget.initialVerse);
    QuranAudioService.instance.currentSurahId.addListener(_onAudioSurahChanged);
    QuranAudioService.instance.currentVerse.addListener(_onAudioVerseChanged);
  }

  void _trackVisibleVerse() {
    if (_isPageMode || _verses.isEmpty) return;
    for (final v in _verses) {
      final ctx = _verseKeys[v.verseNumber]?.currentContext;
      if (ctx != null) {
        final box = ctx.findRenderObject() as RenderBox?;
        if (box != null) {
          final top = box.localToGlobal(Offset.zero).dy;
          if (top >= 60 && top <= 320) {
            if (_focusedVerseNumber != v.verseNumber) {
              setState(() => _focusedVerseNumber = v.verseNumber);
            }
            break;
          }
        }
      }
    }
  }

  void _jumpToFocusedVerse() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _verseKeys[_focusedVerseNumber]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), alignment: 0.05);
      } else if (_scrollController.hasClients && _verses.isNotEmpty) {
        final ratio = (_focusedVerseNumber - 1) / _verses.length;
        _scrollController.jumpTo((_scrollController.position.maxScrollExtent * ratio).clamp(0.0, _scrollController.position.maxScrollExtent));
      }
    });
  }

  Future<void> _loadVerses(Surah targetSurah, {int targetVerse = 1}) async {
    setState(() => _isLoading = true);
    final verses = await DatabaseHelper.instance.getVersesBySurah(targetSurah.id);
    final prefs = await SharedPreferences.getInstance();
    _verseKeys.clear();
    for (final v in verses) {
      _verseKeys[v.verseNumber] = GlobalKey();
    }
    if (!mounted) return;
    setState(() {
      _currentSurah = targetSurah;
      _verses = verses;
      _focusedVerseNumber = targetVerse;
      _bookmarks = prefs.getStringList('bookmarks') ?? [];
      _arabicFontSize = prefs.getDouble('arabic_font_size') ?? 28.0;
      _tajwidEnabled = prefs.getBool('tajwid_enabled') ?? true;
      _showTranslation = prefs.getBool('show_translation') ?? true;
      _showLatin = prefs.getBool('show_latin') ?? false;
      _isLoading = false;
    });
    if (targetVerse > 1) _jumpToFocusedVerse();
  }

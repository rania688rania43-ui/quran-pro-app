import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/localization/app_lang.dart';
import '../../core/models/quran_models.dart';
import '../../core/utils/tajwid_helper.dart';
import '../audio_player/audio_service.dart';
import 'widgets/mushaf_audio_bar.dart';
import 'widgets/surah_dialogs.dart';
import 'widgets/surah_header_card.dart';
import 'widgets/verse_equalizer_bars.dart';


class SurahDetailPage extends StatefulWidget {
  final Surah surah;
  final int initialVerse;
  final VoidCallback? onToggleTheme;
  final bool fromPlaylist;
  const SurahDetailPage({
    super.key,
    required this.surah,
    this.initialVerse = 1,
    this.onToggleTheme,
    this.fromPlaylist = false,
  });

  @override
  State<SurahDetailPage> createState() => _SurahDetailPageState();
}

class _SurahDetailPageState extends State<SurahDetailPage> with WidgetsBindingObserver {
  late Surah _currentSurah;
  List<Surah> _allSurahs = [];
  List<Verse> _verses = [];
  final Map<int, List<Verse>> _versesCache = {};
  final Map<String, List<InlineSpan>> _tajwidSpansCache = {};
  final Map<int, double> _savedScrollOffsets = {};
  final Map<int, int> _savedFocusedVerses = {};
  late PageController _pageController;
  List<String> _bookmarks = [];
  bool _isLoading = true;
  bool _tajwidEnabled = true;
  bool _showTranslation = true;
  bool _showLatin = true;
  bool _isPageMode = false;
  String _rasmType = 'indopak';
  double _arabicFontSize = 28.0;

  int _lastReadSurahId = 1;
  int _lastReadVerseNum = 1;
  final ValueNotifier<int> _focusedVerseNotifier = ValueNotifier<int>(1);
  final ValueNotifier<bool> _isFastScrollingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> _rollingSurahNotifier = ValueNotifier<int>(1);
  final ValueNotifier<bool> _isSurahRollingNotifier = ValueNotifier<bool>(false);
  int? _blinkVerseNumber;
  bool _blinkOn = false;
  bool _isJumping = false;
  double _lastScrollPixels = 0.0;
  DateTime _lastScrollTime = DateTime.now();
  Timer? _fastScrollHideTimer;
  Timer? _surahPillHideTimer;
  Offset? _pointerDownPos;
  double? _dragStartX;
  final ValueNotifier<double> _lastDragRatioNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _lockVerticalNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _lockHorizontalNotifier = ValueNotifier<bool>(false);
  final Map<int, ScrollController> _pageScrollControllers = {};
  ScrollController get _scrollController => _controllerForSurah(_currentSurah.id);
  ScrollController _controllerForSurah(int sId) {
    return _pageScrollControllers.putIfAbsent(sId, () {
      final ctrl = ScrollController(initialScrollOffset: _savedScrollOffsets[sId] ?? 0.0);
      ctrl.addListener(_trackVisibleVerse);
      return ctrl;
    });
  }
  final Map<int, GlobalKey> _verseKeys = {};
  final List<TapGestureRecognizer> _tapRecognizers = [];
  OverlayEntry? _topBannerEntry;
  static const Color _darkGreen = Color(0xFF1E5641);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _currentSurah = widget.surah;
    _rollingSurahNotifier.value = _currentSurah.id;
    _pageController = PageController(initialPage: (_currentSurah.id - 1).clamp(0, 113));
    _focusedVerseNotifier.value = widget.initialVerse;
    if (!QuranAudioService.instance.isPlayerVisible.value) {
      QuranAudioService.instance.currentSurahId.value = _currentSurah.id;
      QuranAudioService.instance.currentVerse.value = widget.initialVerse;
    }
    _controllerForSurah(_currentSurah.id);
    _loadVerses(_currentSurah, targetVerse: widget.initialVerse);
    QuranAudioService.instance.currentSurahId.addListener(_onAudioSurahChanged);
    QuranAudioService.instance.currentVerse.addListener(_onAudioVerseChanged);
    AppLang.currentCode.addListener(_onAppLanguageChanged);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final audio = QuranAudioService.instance;
      if (audio.isPlayerVisible.value && audio.currentSurahId.value == _currentSurah.id) {
        _focusedVerseNotifier.value = audio.currentVerse.value;
        _jumpToFocusedVerse(withBlink: false);
      }
    }
  }

  bool _isDownloadingLang = false;

  void _onAppLanguageChanged() {
    if (mounted && !_isDownloadingLang) {
      _versesCache.clear();
      _loadVerses(_currentSurah, targetVerse: _focusedVerseNotifier.value, shouldJump: false, showLoader: false);
    }
  }
  void _trackVisibleVerse() {
    if (_isJumping || _verses.isEmpty || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.maxScrollExtent <= 0) return;

    final now = DateTime.now();
    final dtMs = now.difference(_lastScrollTime).inMilliseconds;
    if (dtMs < 60) return;

    final deltaPx = (pos.pixels - _lastScrollPixels).abs();
    _lastScrollPixels = pos.pixels;
    _lastScrollTime = now;

    if ((deltaPx / dtMs) > 0.55) {
      if (!_isFastScrollingNotifier.value) {
        _isFastScrollingNotifier.value = true;
      }
      _fastScrollHideTimer?.cancel();
      _fastScrollHideTimer = Timer(const Duration(milliseconds: 650), () {
        if (mounted) {
          _isFastScrollingNotifier.value = false;
        }
      });
    }

    if (QuranAudioService.instance.isPlaying.value &&
        QuranAudioService.instance.currentSurahId.value == _currentSurah.id) {
      return;
    }

    final ratio = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
    final estIdx = (ratio * (_verses.length - 1)).round().clamp(0, _verses.length - 1);
    int visibleVerse = _verses[estIdx].verseNumber;

    double bestTop = double.infinity;
    final startScan = (estIdx - 12).clamp(0, _verses.length - 1);
    final endScan = (estIdx + 12).clamp(0, _verses.length - 1);
    for (int i = startScan; i <= endScan; i++) {
      final vNum = _verses[i].verseNumber;
      final ctx = _verseKeys[vNum]?.currentContext;
      if (ctx != null) {
        final box = ctx.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final dy = box.localToGlobal(Offset.zero).dy;
          if (dy >= 40 && dy < bestTop) {
            bestTop = dy;
            visibleVerse = vNum;
          }
        }
      }
    }

    if (_focusedVerseNotifier.value != visibleVerse) {
      _focusedVerseNotifier.value = visibleVerse;
    }
  }

  void _jumpToTopOfSurah() {
    _isJumping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0.0);
      }
      _focusedVerseNotifier.value = 1;
      _isJumping = false;
    });
  }

  void _jumpToFocusedVerse({bool withBlink = true, bool instant = false}) {
    final targetVerse = _focusedVerseNotifier.value;
    if (targetVerse <= 1) {
      _jumpToTopOfSurah();
      return;
    }
    _isJumping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!instant) await Future.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;

      for (int attempt = 0; attempt < 7; attempt++) {
        if (!mounted) break;
        final ctx = _verseKeys[targetVerse]?.currentContext;
        if (ctx != null) {
          await Scrollable.ensureVisible(
            ctx,
            duration: instant ? Duration.zero : const Duration(milliseconds: 220),
            alignment: 0.18,
          );
          break;
        }
        if (_scrollController.hasClients && _verses.isNotEmpty) {
          final maxExt = _scrollController.position.maxScrollExtent;
          int? nearestRendered;
          int minDiff = 999999;
          for (final entry in _verseKeys.entries) {
            if (entry.value.currentContext != null) {
              final d = (entry.key - targetVerse).abs();
              if (d < minDiff) {
                minDiff = d;
                nearestRendered = entry.key;
              }
            }
          }
          if (nearestRendered != null && minDiff <= 25) {
            final step = ((targetVerse - nearestRendered) * 145.0);
            final nextPx = (_scrollController.offset + step).clamp(0.0, maxExt);
            _scrollController.jumpTo(nextPx);
          } else {
            final ratio = ((targetVerse - 1) / _verses.length).clamp(0.0, 1.0);
            _scrollController.jumpTo((ratio * maxExt).clamp(0.0, maxExt));
          }
        }
        await Future.delayed(const Duration(milliseconds: 75));
      }

      _isJumping = false;
      if (withBlink) _triggerVerseBlink(targetVerse);
    });
  }
  Future<void> _triggerVerseBlink(int verseNum) async {
    for (int i = 0; i < 6; i++) {
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      setState(() {
        _blinkVerseNumber = verseNum;
        _blinkOn = i.isEven;
      });
    }
    if (mounted) setState(() { _blinkVerseNumber = null; _blinkOn = false; });
  }

  Future<void> _prefetchSurah(int sId) async {
    if (sId < 1 || sId > 114 || _versesCache.containsKey(sId)) return;
    final list = await DatabaseHelper.instance.getVersesBySurah(sId);
    if (mounted) {
      setState(() => _versesCache[sId] = list);
    } else {
      _versesCache[sId] = list;
    }
  }

  int _loadRequest = 0;

  // Dipanggil setelah geseran benar-benar berhenti di satu surah
  void _commitSurah(int index) {
    final id = index + 1;
    if (id == _currentSurah.id || _allSurahs.isEmpty) return;

    _loadRequest++; // batalkan load lama
    _savedFocusedVerses[_currentSurah.id] = _focusedVerseNotifier.value;

    final surah = _allSurahs.firstWhere((s) => s.id == id, orElse: () => _currentSurah);
    final cached = _versesCache[id];
    final verse = _savedFocusedVerses[id] ?? 1;

    _verseKeys.clear();
    for (final v in cached ?? <Verse>[]) {
      _verseKeys[v.verseNumber] = GlobalKey();
    }
    setState(() {
      _currentSurah = surah;
      _verses = cached ?? [];
      _isLoading = cached == null;
      _isJumping = false;
    });
    _focusedVerseNotifier.value = verse;

    if (cached == null) {
      _loadVerses(surah, targetVerse: verse, shouldJump: verse > 1, showLoader: false);
    } else {
      _prefetchSurah(id - 1);
      _prefetchSurah(id + 1);
    }
  }

  Future<void> _loadVerses(Surah targetSurah, {int targetVerse = 1, bool shouldJump = true, bool showLoader = true}) async {
    final request = ++_loadRequest;
    final cached = _versesCache[targetSurah.id];
    if (showLoader && cached == null) {
      _isJumping = true;
      setState(() => _isLoading = true);
    }
    if (_allSurahs.isEmpty) _allSurahs = await DatabaseHelper.instance.getAllSurahs();
    final verses = cached ?? await DatabaseHelper.instance.getVersesBySurah(targetSurah.id);
    _versesCache[targetSurah.id] = verses;
    _prefetchSurah(targetSurah.id - 1);
    _prefetchSurah(targetSurah.id + 1);
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || request != _loadRequest) return;
    _verseKeys.clear();
    for (final v in verses) {
      _verseKeys[v.verseNumber] = GlobalKey();
    }

    final audioPlayingSameSurah = QuranAudioService.instance.isPlayerVisible.value &&
        QuranAudioService.instance.currentSurahId.value == targetSurah.id;
    final liveVerse = QuranAudioService.instance.currentVerse.value;
    final effectiveTarget = audioPlayingSameSurah && liveVerse >= 1 && liveVerse <= verses.length
        ? liveVerse
        : targetVerse;

    _rollingSurahNotifier.value = targetSurah.id;
    _focusedVerseNotifier.value = effectiveTarget;
    setState(() {
      _currentSurah = targetSurah;
      _verses = verses;
      _bookmarks = prefs.getStringList('bookmarks') ?? [];
      _lastReadSurahId = prefs.getInt('last_surah_id') ?? 1;
      _lastReadVerseNum = prefs.getInt('last_verse_number') ?? 1;
      _arabicFontSize = prefs.getDouble('arabic_font_size') ?? 28.0;
      _tajwidEnabled = prefs.getBool('tajwid_enabled') ?? true;
      _showTranslation = prefs.getBool('show_translation') ?? true;
      _showLatin = prefs.getBool('show_latin') ?? true;
      _isPageMode = prefs.getBool('is_page_mode') ?? false;
      _rasmType = prefs.getString('rasm_type') ?? 'indopak';
      _isLoading = false;
    });
    if (_pageController.hasClients && _pageController.page?.round() != targetSurah.id - 1) {
      _pageController.jumpToPage(targetSurah.id - 1);
    }
    if (shouldJump) {
      if (effectiveTarget > 1) {
        _jumpToFocusedVerse(withBlink: !audioPlayingSameSurah);
      } else {
        _jumpToTopOfSurah();
      }
    } else {
      _isJumping = false;
    }
  }

  Future<void> _onAudioSurahChanged() async {
    if (!QuranAudioService.instance.isPlayerVisible.value) return;
    final newSurahId = QuranAudioService.instance.currentSurahId.value;
    if (newSurahId != _currentSurah.id && mounted) {
      if (_allSurahs.isEmpty) {
        _allSurahs = await DatabaseHelper.instance.getAllSurahs();
      }
      if (!mounted) return;
      final nextSurah = _allSurahs.firstWhere(
        (s) => s.id == newSurahId,
        orElse: () => Surah(id: newSurahId, nameArabic: '', nameLatin: 'Surah $newSurahId', translationId: '', revelationPlace: 'Mekah', totalVerses: 286),
      );
      await _loadVerses(nextSurah, targetVerse: QuranAudioService.instance.currentVerse.value);
    }
  }

  void _onAudioVerseChanged() {
    if (!mounted) return;
    if (!QuranAudioService.instance.isPlayerVisible.value) return;
    if (QuranAudioService.instance.currentSurahId.value != _currentSurah.id) return;
    final verseNum = QuranAudioService.instance.currentVerse.value;
    _focusedVerseNotifier.value = verseNum;
    if (!_isLoading) {
      _jumpToFocusedVerse(withBlink: false);
    }
  }

  void _showSavedFeedback(String message, {bool isSuccess = true}) {
    if (!mounted) return;
    _topBannerEntry?.remove();
    _topBannerEntry = null;

    final topOffset = MediaQuery.of(context).padding.top + kToolbarHeight + 8;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => Positioned(
        top: topOffset,
        left: 16,
        right: 16,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: isSuccess ? Theme.of(context).primaryColor : Colors.grey.shade800,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.22),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(children: [
              Icon(
                isSuccess ? Icons.check_circle_rounded : Icons.bookmark_remove_outlined,
                color: Colors.white,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ]),
          ),
        ),
      ),
    );

    _topBannerEntry = entry;
    Overlay.of(context).insert(entry);
    Future.delayed(const Duration(seconds: 2), () {
      if (_topBannerEntry == entry) {
        entry.remove();
        _topBannerEntry = null;
      }
    });
  }

  Future<void> _saveLastRead(int verseNumber, {bool notify = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_surah_id', _currentSurah.id);
    await prefs.setString('last_surah_name', _currentSurah.nameLatin);
    await prefs.setInt('last_verse_number', verseNumber);
    if (mounted) {
      setState(() {
        _lastReadSurahId = _currentSurah.id;
        _lastReadVerseNum = verseNumber;
      });
      if (notify) {
        final code = AppLang.currentCode.value;
        final prefix = (code == 'id' || code == 'ms')
            ? 'Berhasil disimpan ke ${AppLang.t('last_read')}'
            : (code == 'ar' ? 'تم الحفظ في ${AppLang.t('last_read')}' : 'Saved to ${AppLang.t('last_read')}');
        _showSavedFeedback('$prefix • ${_currentSurah.nameLatin} : $verseNumber');
      }
    }
  }

  Future<void> _toggleBookmark(int verseNumber) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${_currentSurah.id}:$verseNumber';
    final added = !_bookmarks.contains(key);
    setState(() => added ? _bookmarks.add(key) : _bookmarks.remove(key));
    await prefs.setStringList('bookmarks', _bookmarks);
    final code = AppLang.currentCode.value;
    final prefix = added
        ? ((code == 'id' || code == 'ms')
            ? 'Berhasil disimpan ke ${AppLang.t('tab_bookmark')}'
            : (code == 'ar' ? 'تم الحفظ في ${AppLang.t('tab_bookmark')}' : 'Saved to ${AppLang.t('tab_bookmark')}'))
        : ((code == 'id' || code == 'ms')
            ? 'Dihapus dari ${AppLang.t('tab_bookmark')}'
            : (code == 'ar' ? 'تمت الإزالة من ${AppLang.t('tab_bookmark')}' : 'Removed from ${AppLang.t('tab_bookmark')}'));
    _showSavedFeedback('$prefix • ${_currentSurah.nameLatin} : $verseNumber', isSuccess: added);
  }
  void _showLanguageDialog() {
    final activeCode = AppLang.currentCode.value;
    final activeList = AppLang.supportedLanguages.where((e) => e['code'] == activeCode).toList();
    final othersList = AppLang.supportedLanguages.where((e) => e['code'] != activeCode).toList()
      ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    final orderedLangs = [...activeList, ...othersList];

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          const Icon(Icons.language_rounded, color: _darkGreen, size: 22),
          const SizedBox(width: 8),
          Expanded(child: Text(AppLang.t('app_language'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        content: SizedBox(
          width: 310,
          height: 360,
          child: ListView.builder(
            itemCount: orderedLangs.length,
            itemBuilder: (_, idx) {
              final lang = orderedLangs[idx];
              final code = lang['code'] as String;
              final nativeName = lang['native'] as String;
              final isSel = code == activeCode;
              return ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 14,
                  backgroundColor: isSel ? _darkGreen : Colors.grey.withOpacity(0.15),
                  child: Text(code.toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: isSel ? Colors.white : Colors.grey[700])),
                ),
                title: Text(nativeName, style: TextStyle(fontWeight: isSel ? FontWeight.bold : FontWeight.w500, color: isSel ? _darkGreen : null)),
                trailing: isSel ? const Icon(Icons.check_circle_rounded, color: _darkGreen, size: 20) : null,
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!mounted) return;
                  _isDownloadingLang = true;
                  String statusMsg = nativeName;
                  StateSetter? setProgressState;
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (pCtx) => StatefulBuilder(
                      builder: (_, setDlg) {
                        setProgressState = setDlg;
                        return AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          content: Row(children: [
                            const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.6, color: _darkGreen)),
                            const SizedBox(width: 14),
                            Expanded(child: Text(statusMsg, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
                          ]),
                        );
                      },
                    ),
                  );
                  try {
                    await AppLang.setTranslationLanguage(code, onStatus: (msg) {
                      statusMsg = msg;
                      if (setProgressState != null) setProgressState!(() {});
                    });
                    await AppLang.setLanguage(code);
                  } catch (_) {
                  } finally {
                    _isDownloadingLang = false;
                    if (mounted) Navigator.of(context, rootNavigator: true).pop();
                  }
                  if (mounted) {
                    await _loadVerses(_currentSurah, targetVerse: _focusedVerseNotifier.value, shouldJump: false, showLoader: false);
                  }
                },
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('close')))],
      ),
    );
  }
  void _showJumpToDialog() {
    SurahDialogs.showJumpTo(
      context: context,
      currentSurah: _currentSurah,
      allSurahs: _allSurahs,
      onJump: (surah, verse) => _loadVerses(surah, targetVerse: verse),
    );
  }

  void _showAudioGearPopup() {
    SurahDialogs.showAudioGear(
      context: context,
      fromPlaylist: widget.fromPlaylist,
      allSurahs: _allSurahs,
    );
  }

  void _showVerseActions(Verse verse) {
    final isBookmarked = _bookmarks.contains('${_currentSurah.id}:${verse.verseNumber}');
    SurahDialogs.showVerseActions(
      context: context,
      currentSurah: _currentSurah,
      verse: verse,
      isBookmarked: isBookmarked,
      onFeedback: _showSavedFeedback,
      onToggleBookmark: () => _toggleBookmark(verse.verseNumber),
      onSaveLastRead: () => _saveLastRead(verse.verseNumber, notify: true),
    );
  }
  void _showReadingSettings() {
    SurahDialogs.showReadingSettings(
      context: context,
      arabicFontSize: _arabicFontSize,
      rasmType: _rasmType,
      tajwidEnabled: _tajwidEnabled,
      showLatin: _showLatin,
      showTranslation: _showTranslation,
      isPageMode: _isPageMode,
      onFontSizeChanged: (val) => setState(() { _tajwidSpansCache.clear(); _arabicFontSize = val; }),
      onRasmChanged: (val) => setState(() { _tajwidSpansCache.clear(); _rasmType = val; }),
      onTajwidChanged: (val) => setState(() { _tajwidSpansCache.clear(); _tajwidEnabled = val; }),
      onLatinChanged: (val) => setState(() => _showLatin = val),
      onTranslationChanged: (val) => setState(() => _showTranslation = val),
      onReciterOrGuideUpdated: () => setState(() {}),
    );
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _topBannerEntry?.remove();
    _topBannerEntry = null;
    for (final r in _tapRecognizers) {
      r.dispose();
    }
    _tapRecognizers.clear();
    QuranAudioService.instance.currentSurahId.removeListener(_onAudioSurahChanged);
    QuranAudioService.instance.currentVerse.removeListener(_onAudioVerseChanged);
    AppLang.currentCode.removeListener(_onAppLanguageChanged);
    _fastScrollHideTimer?.cancel();
    _surahPillHideTimer?.cancel();
    _focusedVerseNotifier.dispose();
    _isFastScrollingNotifier.dispose();
    _rollingSurahNotifier.dispose();
    _isSurahRollingNotifier.dispose();
    _lastDragRatioNotifier.dispose();
    _lockVerticalNotifier.dispose();
    _lockHorizontalNotifier.dispose();
    _pageController.dispose();
    for (final ctrl in _pageScrollControllers.values) {
      ctrl.dispose();
    }
    _pageScrollControllers.clear();
    super.dispose();
  }

  void _goToNextSurah() {
    if (_currentSurah.id >= 114 || !_pageController.hasClients) return;
    _pageController.animateToPage(_currentSurah.id, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  void _goToPreviousSurah() {
    if (_currentSurah.id <= 1 || !_pageController.hasClients) return;
    _pageController.animateToPage(_currentSurah.id - 2, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  String _cleanTranslation(String text) {
    return text
        .replaceAll(RegExp(r'(?<=[a-zA-Z\)\!\?\.,”"])\s*\d+\)'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
  }

  static const List<int> _juzPairs = <int>[
    1, 1, 2, 142, 2, 253, 3, 93, 4, 24, 4, 148, 5, 82, 6, 111, 7, 88, 8, 41,
    9, 93, 11, 6, 12, 53, 15, 1, 17, 1, 18, 75, 21, 1, 23, 1, 25, 21, 27, 56,
    29, 46, 33, 31, 36, 28, 39, 32, 41, 47, 46, 1, 51, 31, 58, 1, 67, 1, 78, 1,
  ];

  int _getAccurateJuz(int surahId, int verseNum) {
    int juz = 1;
    for (int i = 0; i < 30; i++) {
      final s = _juzPairs[i * 2];
      final v = _juzPairs[i * 2 + 1];
      if (surahId > s || (surahId == s && verseNum >= v)) {
        juz = i + 1;
      } else {
        break;
      }
    }
    return juz;
  }
  String _toArabicDigits(int n) {
    const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
    return n.toString().split('').map((c) => ar[int.parse(c)]).join();
  }

  InlineSpan _buildAyahEndOrnament(int verseNum, Color inkColor, double fontSize) {
    final arNum = _toArabicDigits(verseNum);
    final isThreeDigits = verseNum >= 100;
    final boxW = fontSize * 1.38;
    final boxH = fontSize * 1.38;
    final numSize = isThreeDigits ? fontSize * 0.38 : fontSize * 0.48;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        offset: Offset(0, -fontSize * 0.16),
        child: Container(
          width: boxW,
          height: boxH,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                '۝',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'LPMQ', fontSize: fontSize * 1.34, color: inkColor, height: 1.0),
              ),
              Align(
                alignment: const Alignment(0.0, 0.24),
                child: Text(
                  arNum,
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'LPMQ',
                    fontSize: numSize,
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(color: inkColor, blurRadius: 0.4)],
                    color: inkColor,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  Widget _buildSurahHeader() {
    return SurahHeaderCard(surah: _currentSurah, arabicFontSize: _arabicFontSize);
  }

  String _verseArabicSource(Verse v) {
    return _rasmType == 'indopak' && v.textIndopak.isNotEmpty ? v.textIndopak : v.textUthmani;
  }

  Widget _buildNextSurahFooter(Color primary) {
    if (widget.fromPlaylist) return const SizedBox(height: 36);
    final isLastSurah = _currentSurah.id >= 114;
    final nextSurah = !isLastSurah && _allSurahs.isNotEmpty
        ? _allSurahs.firstWhere((s) => s.id == _currentSurah.id + 1, orElse: () => _currentSurah)
        : null;
    final message = isLastSurah
        ? 'Alhamdulillah, Anda telah menyelesaikan bacaan hingga surah terakhir.'
        : 'Alhamdulillah, Anda telah menyelesaikan bacaan surah ini.';
    final btnLabel = isLastSurah
        ? 'Al-Fatihah'
        : '${AppLang.t('continue_read')}${nextSurah != null ? ' • ${nextSurah.nameLatin}' : ''}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 42),
      child: Column(
        children: [
          Divider(color: primary.withOpacity(0.22), indent: 48, endIndent: 48),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Colors.grey[600], height: 1.45),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: primary,
              side: BorderSide(color: primary, width: 1.2),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            ),
            onPressed: _goToNextSurah,
            icon: const Icon(Icons.arrow_forward_rounded, size: 16),
            label: Text(btnLabel, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftScrollbar({required Widget child}) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scrollbar(
        controller: _scrollController,
        interactive: true,
        thickness: 6.5,
        radius: const Radius.circular(8),
        child: Directionality(textDirection: TextDirection.ltr, child: child),
      ),
    );
  }

  List<InlineSpan> _getCachedTajwidSpans(int surahId, Verse v, TextStyle baseStyle, bool isDark) {
    final key = '$surahId:${v.verseNumber}:$_rasmType:$_tajwidEnabled:$isDark:${_arabicFontSize.round()}';
    return _tajwidSpansCache.putIfAbsent(
      key,
      () => TajwidHelper.buildTajwidSpans(_verseArabicSource(v), baseStyle, _tajwidEnabled),
    );
  }

  Widget _buildMushafPageView(Color primary, Color defaultArabicColor, int activeVerse, bool isDark) {
    final microStroke = [Shadow(color: defaultArabicColor, blurRadius: 0.35, offset: const Offset(0.22, 0.22))];
    final baseStyle = _rasmType == 'uthmani'
        ? TextStyle(fontFamily: 'UthmaniFont', fontFamilyFallback: const ['LPMQ'], fontSize: _arabicFontSize + 2, height: 2.15, fontWeight: FontWeight.w400, color: defaultArabicColor, shadows: microStroke)
        : TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor, shadows: microStroke);

    const chunkSize = 8;
    final chunkCount = (_verses.length / chunkSize).ceil();

    final listWidget = ValueListenableBuilder<bool>(
      valueListenable: _lockVerticalNotifier,
      builder: (_, lockVert, __) => ListView.builder(
        key: PageStorageKey('surah_mushaf_${_currentSurah.id}'),
        controller: _controllerForSurah(_currentSurah.id),
        physics: lockVert
            ? const NeverScrollableScrollPhysics()
            : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        cacheExtent: 900,
        padding: const EdgeInsets.only(bottom: 120),
        itemCount: chunkCount + 2,
        itemBuilder: (context, index) {
          if (index == 0) return _buildSurahHeader();
          if (index == chunkCount + 1) return _buildNextSurahFooter(primary);

          final start = (index - 1) * chunkSize;
          final end = (start + chunkSize).clamp(0, _verses.length);
          final spans = <InlineSpan>[];

          final isRollingNow = _isSurahRollingNotifier.value;
          for (int i = start; i < end; i++) {
            final v = _verses[i];
            final isAudioThis = !isRollingNow &&
                QuranAudioService.instance.isPlayerVisible.value &&
                QuranAudioService.instance.currentSurahId.value == _currentSurah.id &&
                activeVerse == v.verseNumber;
            final isBlinking = !isRollingNow && _blinkVerseNumber == v.verseNumber && _blinkOn;
            final hlColor = isBlinking ? primary.withOpacity(0.28) : (isAudioThis ? primary.withOpacity(0.18) : null);

            if (!isRollingNow && _verseKeys[v.verseNumber] != null) {
              spans.add(WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: SizedBox(key: _verseKeys[v.verseNumber], width: 0, height: 0),
              ));
            }
            final rawSpans = _getCachedTajwidSpans(_currentSurah.id, v, baseStyle, isDark);
            if (hlColor == null) {
              spans.addAll(rawSpans);
            } else {
              for (final sp in rawSpans) {
                if (sp is TextSpan) {
                  spans.add(TextSpan(
                    text: sp.text,
                    style: (sp.style ?? baseStyle).copyWith(backgroundColor: hlColor),
                  ));
                } else {
                  spans.add(sp);
                }
              }
            }
            spans.add(_buildAyahEndOrnament(v.verseNumber, defaultArabicColor, _arabicFontSize));
          }
          return GestureDetector(
            onTap: () {
              if (start < _verses.length) {
                _focusedVerseNotifier.value = _verses[start].verseNumber;
                _showVerseActions(_verses[start]);
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text.rich(
                TextSpan(children: spans),
                textAlign: TextAlign.right,
                textDirection: TextDirection.rtl,
              ),
            ),
          );
        },
      ),
    );

    return _buildLeftScrollbar(child: listWidget);
  }
  Widget _buildSurahPageBody(int pageSurahId, Color primary, Color defaultArabicColor, int activeVerse, bool playing, bool isDark) {
    final isCurrentPage = pageSurahId == _currentSurah.id;
    final pageSurahObj = isCurrentPage
        ? _currentSurah
        : (_allSurahs.isNotEmpty
            ? _allSurahs.firstWhere((s) => s.id == pageSurahId, orElse: () => Surah(id: pageSurahId, nameArabic: '', nameLatin: 'Surah $pageSurahId', translationId: '', revelationPlace: 'Mekah', totalVerses: QuranAudioService.surahVerseCounts[(pageSurahId - 1).clamp(0, 113)]))
            : Surah(id: pageSurahId, nameArabic: '', nameLatin: 'Surah $pageSurahId', translationId: '', revelationPlace: 'Mekah', totalVerses: QuranAudioService.surahVerseCounts[(pageSurahId - 1).clamp(0, 113)]));
    final pageVerses = isCurrentPage ? _verses : (_versesCache[pageSurahId] ?? <Verse>[]);

    Widget buildOtherHeader() {
      return SurahHeaderCard(surah: pageSurahObj, arabicFontSize: _arabicFontSize);
    }

    if ((_isLoading && isCurrentPage) || pageVerses.isEmpty) {
      if (!isCurrentPage) {
        _prefetchSurah(pageSurahId);
      }
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        children: [isCurrentPage ? _buildSurahHeader() : buildOtherHeader()],
      );
    }
    if (_isPageMode) {
      if (isCurrentPage) {
        return _buildMushafPageView(primary, defaultArabicColor, activeVerse, isDark);
      }
      final microStroke = [Shadow(color: defaultArabicColor, blurRadius: 0.35, offset: const Offset(0.22, 0.22))];
      final baseStyle = _rasmType == 'uthmani'
          ? TextStyle(fontFamily: 'UthmaniFont', fontFamilyFallback: const ['LPMQ'], fontSize: _arabicFontSize + 2, height: 2.15, fontWeight: FontWeight.w400, color: defaultArabicColor, shadows: microStroke)
          : TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor, shadows: microStroke);
      const chunkSize = 5;
      final chunkCount = (pageVerses.length / chunkSize).ceil();
      return ListView.builder(
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        cacheExtent: 900,
        padding: const EdgeInsets.only(bottom: 120),
        itemCount: chunkCount + 2,
        itemBuilder: (context, index) {
          if (index == 0) return buildOtherHeader();
          if (index == chunkCount + 1) return _buildNextSurahFooter(primary);
          final start = (index - 1) * chunkSize;
          final end = (start + chunkSize).clamp(0, pageVerses.length);
          final spans = <InlineSpan>[];
          for (int i = start; i < end; i++) {
            final v = pageVerses[i];
            spans.addAll(_getCachedTajwidSpans(pageSurahObj.id, v, baseStyle, isDark));
            spans.add(_buildAyahEndOrnament(v.verseNumber, defaultArabicColor, _arabicFontSize));
          }
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text.rich(TextSpan(children: spans), textAlign: TextAlign.right, textDirection: TextDirection.rtl),
          );
        },
      );
    }

    final microStroke = [Shadow(color: defaultArabicColor, blurRadius: 0.35, offset: const Offset(0.22, 0.22))];
    final baseStyle = _rasmType == 'uthmani'
        ? TextStyle(fontFamily: 'UthmaniFont', fontFamilyFallback: const ['LPMQ'], fontSize: _arabicFontSize + 2, height: 2.15, fontWeight: FontWeight.w400, color: defaultArabicColor, shadows: microStroke)
        : TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor, shadows: microStroke);

    final listWidget = ValueListenableBuilder<bool>(
      valueListenable: _lockVerticalNotifier,
      builder: (_, lockVert, __) => ListView.builder(
        key: PageStorageKey('surah_list_$pageSurahId'),
        controller: _controllerForSurah(pageSurahId),
        physics: lockVert
            ? const NeverScrollableScrollPhysics()
            : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        cacheExtent: 900,
        padding: const EdgeInsets.only(bottom: 120),
        itemCount: pageVerses.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          if (isCurrentPage) return _buildSurahHeader();
          return buildOtherHeader();
        }
        if (index == pageVerses.length + 1) return _buildNextSurahFooter(primary);
        final verse = pageVerses[index - 1];
        final isThisVerseActive = isCurrentPage && QuranAudioService.instance.isPlayerVisible.value && QuranAudioService.instance.currentSurahId.value == pageSurahObj.id && activeVerse == verse.verseNumber;
        final isThisVersePlaying = isThisVerseActive && playing;
        final isBookmarked = _bookmarks.contains('${pageSurahObj.id}:${verse.verseNumber}');
        final isLastRead = _lastReadSurahId == pageSurahObj.id && _lastReadVerseNum == verse.verseNumber;
        final isBlinking = isCurrentPage && _blinkVerseNumber == verse.verseNumber && _blinkOn;
        final altBg = verse.verseNumber.isEven ? (isDark ? Colors.white.withOpacity(0.03) : const Color(0xFFF2ECE0)) : Colors.transparent;
        final rowBg = isBlinking ? primary.withOpacity(0.25) : (isThisVerseActive ? primary.withOpacity(0.16) : altBg);

        return InkWell(
          key: isCurrentPage ? _verseKeys[verse.verseNumber] : null,
          onTap: isCurrentPage ? () { _focusedVerseNotifier.value = verse.verseNumber; _showVerseActions(verse); } : null,
          onLongPress: isCurrentPage ? () { _focusedVerseNotifier.value = verse.verseNumber; _showVerseActions(verse); } : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(color: rowBg, border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.18)))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                CircleAvatar(radius: 15, backgroundColor: isThisVerseActive ? (isDark ? const Color(0xFF3A3A3A) : primary) : (isDark ? const Color(0xFF242424) : primary.withOpacity(0.12)), child: Text('${verse.verseNumber}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isThisVerseActive ? Colors.white : (isDark ? const Color(0xFFF5F5F5) : primary)))),
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    if (isThisVerseActive) {
                      QuranAudioService.instance.togglePlayPause();
                    } else {
                      QuranAudioService.instance.playSurahFromVerse(pageSurahObj.id, verse.verseNumber);
                    }
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isThisVerseActive ? (isDark ? const Color(0xFF3A3A3A) : primary) : (isDark ? const Color(0xFF242424) : primary.withOpacity(0.12)),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: isThisVerseActive
                        ? VerseEqualizerBars(isPlaying: isThisVersePlaying, color: Colors.white)
                        : Icon(Icons.play_arrow_rounded, color: isDark ? const Color(0xFFE0E0E0) : primary, size: 21),
                  ),
                ),
                const Spacer(),
                if (isLastRead) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.push_pin_rounded, color: isDark ? const Color(0xFFE0E0E0) : primary, size: 20)),
                if (isBookmarked) IconButton(icon: const Icon(Icons.bookmark, color: Colors.orange), onPressed: () => _toggleBookmark(verse.verseNumber)),
              ]),
              const SizedBox(height: 8),
              RichText(
                textAlign: TextAlign.right,
                textDirection: TextDirection.rtl,
                text: TextSpan(
                  children: [
                    ..._getCachedTajwidSpans(pageSurahObj.id, verse, baseStyle, isDark),
                    _buildAyahEndOrnament(verse.verseNumber, defaultArabicColor, _arabicFontSize),
                  ],
                ),
              ),
              Builder(builder: (_) {
                final langCode = AppLang.currentCode.value;
                final latinSrc = (langCode == 'id' || langCode == 'ms') ? verse.transliterationId : verse.transliteration;
                if (!_showLatin || latinSrc.isEmpty) return const SizedBox.shrink();
                return Padding(padding: const EdgeInsets.only(top: 10), child: Text(TajwidHelper.toLatin(latinSrc), style: TextStyle(fontSize: 14, color: isDark ? const Color(0xFFD6D6D6) : primary, height: 1.45)));
              }),
              if (_showTranslation) ...[const SizedBox(height: 10), Text(_cleanTranslation(verse.translationId), style: const TextStyle(fontSize: 15.5, height: 1.55))],
            ]),
          ),
        );
      },
      ),
    );

    return isCurrentPage ? _buildLeftScrollbar(child: listWidget) : listWidget;
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultArabicColor = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF1F1A17);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF141414) : Color.lerp(primary, Colors.black, 0.18)!,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: InkWell(
          onTap: _showJumpToDialog,
          borderRadius: BorderRadius.circular(8),
          child: ValueListenableBuilder<int>(
            valueListenable: _rollingSurahNotifier,
            builder: (_, rollId, __) {
              final activeSurahObj = _allSurahs.isNotEmpty
                  ? _allSurahs.firstWhere((s) => s.id == rollId, orElse: () => _currentSurah)
                  : _currentSurah;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(activeSurahObj.nameLatin, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5, color: Colors.white)),
                ValueListenableBuilder<int>(
                  valueListenable: _focusedVerseNotifier,
                  builder: (_, focusedNum, __) {
                    final juzNum = _getAccurateJuz(rollId, focusedNum);
                return Text(
                  '${AppLang.t('juz')} $juzNum',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                );
              },
            ),
          ]);
            },
          ),
        ),
        actions: [
          InkWell(
            onTap: _showLanguageDialog,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.15), borderRadius: BorderRadius.circular(14)),
              child: Text(AppLang.currentCode.value.toUpperCase(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(_isPageMode ? Icons.view_agenda_outlined : Icons.auto_stories_outlined),
            onPressed: () async {
              final nextMode = !_isPageMode;
              final audio = QuranAudioService.instance;
              if (audio.isPlayerVisible.value && audio.currentSurahId.value == _currentSurah.id) {
                _focusedVerseNotifier.value = audio.currentVerse.value;
              }
              setState(() => _isPageMode = nextMode);
              _jumpToFocusedVerse(withBlink: false);
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('is_page_mode', nextMode);
            },
          ),
          if (widget.onToggleTheme != null) IconButton(visualDensity: VisualDensity.compact, icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined), onPressed: widget.onToggleTheme),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.settings_outlined), onPressed: _showReadingSettings),
        ],
      ),
      body: Stack(
        children: [
          NotificationListener<OverscrollNotification>(
            onNotification: (notif) {
              if (notif.overscroll > 45 && notif.metrics.pixels >= notif.metrics.maxScrollExtent - 10) _goToNextSurah();
              return false;
            },
            child: Listener(
              onPointerDown: (e) {
                _pointerDownPos = e.position;
                _dragStartX = e.position.dx;
                _lastDragRatioNotifier.value = 0.0;
                _lockVerticalNotifier.value = false;
                _lockHorizontalNotifier.value = false;
              },
              onPointerMove: (e) {
                if (_dragStartX != null) {
                  final screenW = MediaQuery.of(context).size.width;
                  if (screenW > 0) {
                    _lastDragRatioNotifier.value = ((e.position.dx - _dragStartX!).abs() / screenW).clamp(0.0, 1.0);
                  }
                }
                final start = _pointerDownPos;
                if (start == null) return;
                final dx = (e.position.dx - start.dx).abs();
                final dy = (e.position.dy - start.dy).abs();
                if (dx + dy < 6) return;
                final angleFromHorizontal = math.atan2(dy, dx) * 180 / math.pi;
                if (angleFromHorizontal <= 20.0) {
                  if (!_lockVerticalNotifier.value) _lockVerticalNotifier.value = true;
                  if (_lockHorizontalNotifier.value) _lockHorizontalNotifier.value = false;
                } else {
                  if (!_lockHorizontalNotifier.value) _lockHorizontalNotifier.value = true;
                  if (_lockVerticalNotifier.value) _lockVerticalNotifier.value = false;
                  if (_pageController.hasClients && _pageController.position.haveDimensions) {
                    final curPage = _pageController.page ?? _pageController.initialPage.toDouble();
                    if ((curPage - curPage.round()).abs() > 0.005) {
                      final settledIdx = curPage.round().clamp(0, 113);
                      _pageController.jumpToPage(settledIdx);
                      _commitSurah(settledIdx);
                    }
                  }
                }
                _pointerDownPos = null;
              },
              onPointerUp: (_) {
                _pointerDownPos = null;
                _dragStartX = null;
                _lockVerticalNotifier.value = false;
                _lockHorizontalNotifier.value = false;
              },
              onPointerCancel: (_) {
                _pointerDownPos = null;
                _dragStartX = null;
                _lockVerticalNotifier.value = false;
                _lockHorizontalNotifier.value = false;
              },
              child: NotificationListener<ScrollNotification>(
                onNotification: (sn) {
                  if (sn.metrics.axis != Axis.horizontal || sn.depth != 0) return false;
                  if (sn is ScrollUpdateNotification) {
                    _isSurahRollingNotifier.value = true;
                    _surahPillHideTimer?.cancel();
                    _surahPillHideTimer = Timer(const Duration(milliseconds: 450), () {
                      if (!mounted) return;
                      _isSurahRollingNotifier.value = false;
                      if (_isPageMode) setState(() {});
                    });
                  } else if (sn is ScrollEndNotification && _pageController.hasClients && _pageController.position.haveDimensions) {
                    final p = _pageController.page!;
                    if ((p - p.round()).abs() < 0.01) _commitSurah(p.round());
                  }
                  return false;
                },
                child: PageView.builder(
                  controller: _pageController,
                  reverse: true,
                  pageSnapping: false,
                  allowImplicitScrolling: false,
                  dragStartBehavior: DragStartBehavior.down,
                  physics: widget.fromPlaylist
                      ? const NeverScrollableScrollPhysics()
                      : _RealCubeScrollPhysics(dragRatioNotifier: _lastDragRatioNotifier),
                  itemCount: 114,
                onPageChanged: (pageIdx) {
                  final landedId = pageIdx + 1;
                  _rollingSurahNotifier.value = landedId;
                  if (landedId != _currentSurah.id && _scrollController.positions.length == 1) {
                    _savedScrollOffsets[_currentSurah.id] = _scrollController.offset;
                  }
                },
                itemBuilder: (context, pageIdx) {
                  final pageSurahId = pageIdx + 1;
                  return AnimatedBuilder(
                    animation: _pageController,
                    child: RepaintBoundary(
                      child: ValueListenableBuilder<int>(
                        valueListenable: QuranAudioService.instance.currentVerse,
                        builder: (_, activeVerse, __) => ValueListenableBuilder<bool>(
                          valueListenable: QuranAudioService.instance.isPlaying,
                          builder: (_, playing, __) => _buildSurahPageBody(pageSurahId, primary, defaultArabicColor, activeVerse, playing, isDark),
                        ),
                      ),
                    ),
                    builder: (context, child) {
                      double pageOffset = 0.0;
                      if (_pageController.hasClients && _pageController.position.haveDimensions) {
                        pageOffset = (_pageController.page ?? pageIdx.toDouble()) - pageIdx;
                      }
                      final clamped = pageOffset.clamp(-1.0, 1.0);
                      if (clamped.abs() < 0.001) return child!;
                      final isLeavingLeft = clamped > 0;
                      final angle = -clamped * (math.pi / 2.35);
                      final shadowOpacity = (clamped.abs() * 0.28).clamp(0.0, 0.28);
                      return Transform(
                        alignment: isLeavingLeft ? Alignment.centerLeft : Alignment.centerRight,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.001)
                          ..rotateY(angle),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            child!,
                            if (shadowOpacity > 0.01)
                              IgnorePointer(
                                child: ColoredBox(
                                  color: Colors.black.withOpacity(shadowOpacity),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            ),
          ),
          Positioned(
            left: 18,
            top: 16,
            child: ValueListenableBuilder<bool>(
              valueListenable: _isSurahRollingNotifier,
              builder: (_, isRolling, __) => IgnorePointer(
                ignoring: !isRolling,
                child: AnimatedOpacity(
                  opacity: isRolling ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  child: ValueListenableBuilder<int>(
                    valueListenable: _rollingSurahNotifier,
                    builder: (_, rollSurahNum, __) => Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: isDark ? const Color(0xFF2C2C2C) : primary,
                        border: isDark ? Border.all(color: Colors.white24, width: 1) : null,
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.28), blurRadius: 6, offset: const Offset(0, 2))],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${AppLang.t('surah')} $rollSurahNum',
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 18,
            top: 16,
            child: ValueListenableBuilder<bool>(
              valueListenable: _isSurahRollingNotifier,
              builder: (_, isRolling, __) => ValueListenableBuilder<bool>(
                valueListenable: _isFastScrollingNotifier,
                builder: (_, isFast, __) {
                  final showVersePill = isFast && !isRolling;
                  return IgnorePointer(
                    ignoring: !showVersePill,
                    child: AnimatedOpacity(
                      opacity: showVersePill ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: ValueListenableBuilder<int>(
                        valueListenable: _focusedVerseNotifier,
                        builder: (_, focusedNum, __) => Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark ? const Color(0xFF2C2C2C) : primary,
                            border: isDark ? Border.all(color: Colors.white24, width: 1) : null,
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.28), blurRadius: 6, offset: const Offset(0, 2))],
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '$focusedNum',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(fontSize: focusedNum >= 100 ? 10.5 : 12, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 14,
            right: 14,
            child: MushafFloatingAudioBanner(
              currentSurahId: _currentSurah.id,
              allSurahs: _allSurahs,
              onJumpToPlaying: (surah, verse) => _loadVerses(surah, targetVerse: verse),
            ),
          ),

        ],
      ),
      bottomNavigationBar: MushafBottomAudioBar(
        currentSurah: _currentSurah,
        allSurahs: _allSurahs,
        onOpenRepeatSettings: _showAudioGearPopup,
        onSwitchSurah: (surah, verse) => _loadVerses(surah, targetVerse: verse),
        onFocusVerse: (verse) {
          _focusedVerseNotifier.value = verse;
          _jumpToFocusedVerse(withBlink: true);
        },
      ),

    );
  }
}

class _RealCubeScrollPhysics extends ScrollPhysics {
  final ValueNotifier<double>? dragRatioNotifier;
  const _RealCubeScrollPhysics({super.parent, this.dragRatioNotifier});

  @override
  _RealCubeScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _RealCubeScrollPhysics(parent: buildParent(ancestor), dragRatioNotifier: dragRatioNotifier);
  }

  @override
  double? get dragStartDistanceMotionThreshold => 3.0;

  @override
  double get minFlingDistance => 4.0;

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if ((velocity <= 0.0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0.0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    final pageWidth = position.viewportDimension;
    if (pageWidth <= 0) return super.createBallisticSimulation(position, velocity);

    final currentPage = position.pixels / pageWidth;
    final absV = velocity.abs();
    final dir = velocity >= 0 ? 1.0 : -1.0;
    final ratio = dragRatioNotifier?.value ?? 0.0;
    double targetPage;

    if (absV < tolerance.velocity) {
      targetPage = currentPage.roundToDouble();
    } else if (absV < 1100.0 || ratio <= 0.25) {
      // Geseran pelan (semua jarak) atau geseran pendek (<= 25% layar) -> tetap 1 halaman
      targetPage = velocity > 0 ? currentPage.ceilToDouble() : currentPage.floorToDouble();
    } else if (ratio <= 0.55) {
      // Geseran sedang (25% - 55% layar) + cepat -> 5 halaman
      targetPage = (currentPage + dir * 5.0).roundToDouble();
    } else {
      // Geseran panjang (> 55% layar) + cepat -> 5 sampai 20 halaman
      final extra = ((absV - 1100.0) / 140.0).clamp(0.0, 15.0);
      targetPage = (currentPage + dir * (5.0 + extra)).roundToDouble();
    }

    final targetPixels = (targetPage * pageWidth).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((targetPixels - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      const SpringDescription(mass: 0.7, stiffness: 95.0, damping: 18.5),
      position.pixels,
      targetPixels,
      velocity,
      tolerance: tolerance,
    );
  }
}

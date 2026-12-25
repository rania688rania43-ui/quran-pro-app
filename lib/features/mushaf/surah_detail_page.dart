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
  static List<Surah> _globalAllSurahs = [];
  static final Map<int, List<Verse>> _globalVersesCache = {};
  static final Map<String, List<InlineSpan>> _globalTajwidCache = {};
  static bool _isPreloadingAll = false;

  static Future<void> _ensureAllQuranInMemory() async {
    if (_globalVersesCache.length >= 114 || _isPreloadingAll) return;
    _isPreloadingAll = true;
    try {
      if (_globalAllSurahs.isEmpty) {
        _globalAllSurahs = await DatabaseHelper.instance.getAllSurahs();
      }
      for (int batchStart = 1; batchStart <= 114; batchStart += 16) {
        final batchEnd = (batchStart + 15).clamp(1, 114);
        final futures = <Future<void>>[];
        for (int sId = batchStart; sId <= batchEnd; sId++) {
          if (!_globalVersesCache.containsKey(sId)) {
            futures.add(DatabaseHelper.instance.getVersesBySurah(sId).then((v) {
              _globalVersesCache[sId] = v;
            }));
          }
        }
        await Future.wait(futures);
      }
    } catch (_) {
    } finally {
      _isPreloadingAll = false;
    }
  }

  late Surah _currentSurah;
  List<Surah> get _allSurahs => _globalAllSurahs;
  List<Verse> _verses = [];
  final Map<int, double> _savedScrollOffsets = {};
  final Map<int, int> _savedFocusedVerses = {};
  late PageController _pageController;
  List<String> _bookmarks = [];
  bool _isLoading = true;
  bool _tajwidEnabled = true;
  bool _showTranslation = true;
  bool _showLatin = true;
  bool _isPageMode = false;
  int _modeEpoch = 0;
  String _rasmType = 'indopak';
  double _arabicFontSize = 28.0;

  int _lastReadSurahId = 1;
  int _lastReadVerseNum = 1;
  final ValueNotifier<int> _focusedVerseNotifier = ValueNotifier<int>(1);
  final ValueNotifier<bool> _isFastScrollingNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<int> _rollingSurahNotifier = ValueNotifier<int>(1);
  final ValueNotifier<bool> _isVerticalScrollingNotifier = ValueNotifier<bool>(false);
  int? _blinkVerseNumber;
  bool _blinkOn = false;
  bool _isJumping = false;
  bool _isProgrammaticPageJump = false;
  int _playlistAnchorVerse = 1;
  double _lastScrollPixels = 0.0;
  DateTime _lastScrollTime = DateTime.now();
  Timer? _fastScrollHideTimer;
  Timer? _verticalScrollLockTimer;
  Timer? _blinkTimer;
  final Map<int, ScrollController> _pageScrollControllers = {};
  ScrollController get _scrollController => _controllerForSurah(_currentSurah.id);
  ScrollController _controllerForSurah(int sId) {
    return _pageScrollControllers.putIfAbsent(sId, () {
      final ctrl = ScrollController(initialScrollOffset: _savedScrollOffsets[sId] ?? 0.0);
      ctrl.addListener(() {
        if (sId == _currentSurah.id) _trackVisibleVerse();
      });
      return ctrl;
    });
  }
  final Map<int, Map<int, GlobalKey>> _surahVerseKeys = {};
  Map<int, GlobalKey> get _verseKeys => _surahVerseKeys.putIfAbsent(_currentSurah.id, () => {});
  GlobalKey _keyForVerse(int sId, int vNum) =>
      _surahVerseKeys.putIfAbsent(sId, () => {}).putIfAbsent(vNum, () => GlobalKey());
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
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _arabicFontSize = prefs.getDouble('arabic_font_size') ?? 28.0;
        _tajwidEnabled = prefs.getBool('tajwid_enabled') ?? true;
        _showTranslation = prefs.getBool('show_translation') ?? true;
        _showLatin = prefs.getBool('show_latin') ?? true;
        _isPageMode = prefs.getBool('is_page_mode') ?? false;
        _rasmType = prefs.getString('rasm_type') ?? 'indopak';
      });
    });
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
      _globalVersesCache.clear();
      _ensureAllQuranInMemory();
      _loadVerses(_currentSurah, targetVerse: _focusedVerseNotifier.value, shouldJump: false, showLoader: false);
    }
  }
  void _trackVisibleVerse() {
    if (_isJumping || _verses.isEmpty || !_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final totalSpan = pos.maxScrollExtent - pos.minScrollExtent;
    if (totalSpan <= 0) return;

    final now = DateTime.now();
    final dtMs = now.difference(_lastScrollTime).inMilliseconds;
    if (dtMs < 65) return;

    final deltaPx = (pos.pixels - _lastScrollPixels).abs();
    _lastScrollPixels = pos.pixels;
    _lastScrollTime = now;

    if ((deltaPx / dtMs) > 0.60) {
      if (!_isFastScrollingNotifier.value) {
        _isFastScrollingNotifier.value = true;
      }
      _fastScrollHideTimer?.cancel();
      _fastScrollHideTimer = Timer(const Duration(milliseconds: 600), () {
        if (mounted) {
          _isFastScrollingNotifier.value = false;
        }
      });
    }

    if (QuranAudioService.instance.isPlaying.value &&
        QuranAudioService.instance.currentSurahId.value == _currentSurah.id) {
      return;
    }

    int? visibleVerse;
    double bestTop = double.infinity;
    final keysMap = _verseKeys;
    for (final entry in keysMap.entries) {
      final ctx = entry.value.currentContext;
      if (ctx != null) {
        final box = ctx.findRenderObject() as RenderBox?;
        if (box != null && box.hasSize) {
          final dy = box.localToGlobal(Offset.zero).dy;
          if (dy >= 48 && dy < bestTop) {
            bestTop = dy;
            visibleVerse = entry.key;
          }
        }
      }
    }

    if (visibleVerse != null && _focusedVerseNotifier.value != visibleVerse) {
      _focusedVerseNotifier.value = visibleVerse;
    }
  }

  void _jumpToTopOfSurah() {
    _isJumping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.minScrollExtent);
      }
      _focusedVerseNotifier.value = 1;
      _isJumping = false;
    });
  }

  BuildContext? _findTargetVerseContext(int targetVerse) {
    final keysMap = _verseKeys;
    final direct = keysMap[targetVerse]?.currentContext;
    if (direct != null) return direct;
    if (_isPageMode) {
      for (int offset = 1; offset < 8; offset++) {
        final candidate = targetVerse - offset;
        if (candidate < 1) break;
        final ctx = keysMap[candidate]?.currentContext;
        if (ctx != null) return ctx;
      }
    }
    return null;
  }

  void _jumpToFocusedVerse({bool withBlink = true}) {
    final targetSurahId = _currentSurah.id;
    final targetVerse = _focusedVerseNotifier.value;
    if (targetVerse <= 1) {
      _jumpToTopOfSurah();
      return;
    }
    _isJumping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _currentSurah.id != targetSurahId) {
        _isJumping = false;
        return;
      }
      final ctrl = _controllerForSurah(targetSurahId);
      final topTarget = MediaQuery.of(context).padding.top + kToolbarHeight + 10.0;

      for (int attempt = 0; attempt < 16; attempt++) {
        if (!mounted || _currentSurah.id != targetSurahId) break;
        final ctx = _findTargetVerseContext(targetVerse);
        if (ctx != null) {
          final box = ctx.findRenderObject() as RenderBox?;
          if (box != null && box.hasSize && ctrl.hasClients) {
            final dy = box.localToGlobal(Offset.zero).dy;
            final diff = dy - topTarget;
            if (diff.abs() <= 4.0) break;
            final minExt = ctrl.position.minScrollExtent;
            final maxExt = ctrl.position.maxScrollExtent;
            final nextPx = (ctrl.offset + diff).clamp(minExt, maxExt);
            if ((nextPx - ctrl.offset).abs() <= 1.0) break;
            ctrl.jumpTo(nextPx);
            await Future.delayed(const Duration(milliseconds: 24));
            continue;
          }
        }
        if (ctrl.hasClients && _verses.isNotEmpty) {
          final minExt = ctrl.position.minScrollExtent;
          final maxExt = ctrl.position.maxScrollExtent;
          final span = maxExt - minExt;
          if (span > 0) {
            int? nearestRendered;
            for (final k in _verseKeys.keys) {
              if (_verseKeys[k]?.currentContext != null) {
                nearestRendered = k;
                break;
              }
            }
            if (nearestRendered != null && (targetVerse - nearestRendered).abs() <= 5) {
              final dir = targetVerse > nearestRendered ? 1.0 : -1.0;
              final nextPx = (ctrl.offset + dir * 280.0).clamp(minExt, maxExt);
              if ((nextPx - ctrl.offset).abs() <= 1.0) break;
              ctrl.jumpTo(nextPx);
            } else {
              final ratio = ((targetVerse - 1) / _verses.length).clamp(0.0, 1.0);
              ctrl.jumpTo((minExt + ratio * span).clamp(minExt, maxExt));
            }
          }
        }
        await Future.delayed(const Duration(milliseconds: 30));
      }
      _isJumping = false;
      if (withBlink && mounted && _currentSurah.id == targetSurahId) {
        _triggerVerseBlink(targetVerse);
      }
    });
  }
  void _triggerVerseBlink(int verseNum) {
    _blinkTimer?.cancel();
    int tick = 0;
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 300), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (tick >= 6) {
        timer.cancel();
        setState(() {
          _blinkVerseNumber = null;
          _blinkOn = false;
        });
        return;
      }
      setState(() {
        _blinkVerseNumber = verseNum;
        _blinkOn = tick.isEven;
      });
      tick++;
    });
  }

  Future<void> _prefetchSurah(int sId) async {
    if (sId < 1 || sId > 114 || _globalVersesCache.containsKey(sId)) return;
    final list = await DatabaseHelper.instance.getVersesBySurah(sId);
    _globalVersesCache[sId] = list;
  }

  int _loadRequest = 0;

  // Dipanggil setelah geseran benar-benar berhenti di satu surah
  void _commitSurah(int index) {
    final id = index + 1;
    if (id == _currentSurah.id || _allSurahs.isEmpty) return;

    _loadRequest++;
    _blinkTimer?.cancel();
    _blinkVerseNumber = null;
    _blinkOn = false;
    _lastScrollPixels = 0.0;
    _lastScrollTime = DateTime.now();
    if (_focusedVerseNotifier.value > 1 || !_savedFocusedVerses.containsKey(_currentSurah.id)) {
      _savedFocusedVerses[_currentSurah.id] = _focusedVerseNotifier.value;
    }

    final surah = (id >= 1 && id <= _allSurahs.length) ? _allSurahs[id - 1] : _currentSurah;
    final cached = _globalVersesCache[id];
    final verse = _savedFocusedVerses[id] ?? 1;

    for (final v in cached ?? <Verse>[]) {
      _keyForVerse(id, v.verseNumber);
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
    } else if (verse > 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _currentSurah.id != id) return;
        final ctrl = _controllerForSurah(id);
        if (ctrl.hasClients && ctrl.offset <= 2.0) {
          final minExt = ctrl.position.minScrollExtent;
          final maxExt = ctrl.position.maxScrollExtent;
          final span = maxExt - minExt;
          if (span > 0 && cached.isNotEmpty) {
            final ratio = ((verse - 1) / cached.length).clamp(0.0, 1.0);
            ctrl.jumpTo((minExt + ratio * span).clamp(minExt, maxExt));
          }
          _jumpToFocusedVerse(withBlink: false);
        }
      });
    }
  }

  Future<void> _loadVerses(Surah targetSurah, {int targetVerse = 1, bool shouldJump = true, bool showLoader = true}) async {
    final request = ++_loadRequest;
    final cached = _globalVersesCache[targetSurah.id];
    if (showLoader && cached == null) {
      _isJumping = true;
      setState(() => _isLoading = true);
    }
    if (_globalAllSurahs.isEmpty) {
      _globalAllSurahs = await DatabaseHelper.instance.getAllSurahs();
    }
    final verses = cached ?? await DatabaseHelper.instance.getVersesBySurah(targetSurah.id);
    _globalVersesCache[targetSurah.id] = verses;
    _ensureAllQuranInMemory();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || request != _loadRequest) return;
    for (final v in verses) {
      _keyForVerse(targetSurah.id, v.verseNumber);
    }

    final audioPlayingSameSurah = QuranAudioService.instance.isPlayerVisible.value &&
        QuranAudioService.instance.currentSurahId.value == targetSurah.id;
    final liveVerse = QuranAudioService.instance.currentVerse.value;
    final effectiveTarget = audioPlayingSameSurah && liveVerse >= 1 && liveVerse <= verses.length
        ? liveVerse
        : targetVerse;

    _rollingSurahNotifier.value = targetSurah.id;
    _focusedVerseNotifier.value = effectiveTarget;
    _playlistAnchorVerse = effectiveTarget;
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
      final wasProg = _isProgrammaticPageJump;
      _isProgrammaticPageJump = true;
      _pageController.jumpToPage(targetSurah.id - 1);
      await Future.delayed(const Duration(milliseconds: 60));
      _isProgrammaticPageJump = wasProg;
      if (!mounted) return;
    }
    if (shouldJump) {
      if (effectiveTarget > 1) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _currentSurah.id == targetSurah.id) {
            _jumpToFocusedVerse(withBlink: !audioPlayingSameSurah);
          }
        });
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
      if (_globalAllSurahs.isEmpty) {
        _globalAllSurahs = await DatabaseHelper.instance.getAllSurahs();
      }
      if (!mounted) return;
      final nextSurah = _allSurahs.firstWhere(
        (s) => s.id == newSurahId,
        orElse: () => Surah(id: newSurahId, nameArabic: '', nameLatin: 'Surah $newSurahId', translationId: '', revelationPlace: 'Mekah', totalVerses: 286),
      );
      final targetV = QuranAudioService.instance.currentVerse.value;
      _isProgrammaticPageJump = true;
      try {
        await _loadVerses(nextSurah, targetVerse: targetV, shouldJump: false);
        if (!mounted) return;
        if (_pageController.hasClients && _pageController.position.haveDimensions) {
          _pageController.jumpToPage((newSurahId - 1).clamp(0, 113));
        }
        _focusedVerseNotifier.value = targetV;
        _savedFocusedVerses[newSurahId] = targetV;
        setState(() {});
        await Future.delayed(const Duration(milliseconds: 110));
      } finally {
        _isProgrammaticPageJump = false;
      }
      if (!mounted) return;
      if (targetV > 1) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _currentSurah.id != newSurahId) return;
          final ctrl = _controllerForSurah(newSurahId);
          if (ctrl.hasClients && _verses.isNotEmpty) {
            final minExt = ctrl.position.minScrollExtent;
            final maxExt = ctrl.position.maxScrollExtent;
            final span = maxExt - minExt;
            if (span > 0) {
              final ratio = ((targetV - 1) / _verses.length).clamp(0.0, 1.0);
              ctrl.jumpTo((minExt + ratio * span).clamp(minExt, maxExt));
            }
          }
          _jumpToFocusedVerse(withBlink: false);
        });
      } else {
        _jumpToTopOfSurah();
      }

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
    final bannerBg = isSuccess ? Theme.of(context).primaryColor : Colors.grey.shade800;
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
              color: bannerBg,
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
                  BuildContext? progressCtx;
                  _isDownloadingLang = true;
                  String statusMsg = nativeName;
                  StateSetter? setProgressState;
                  showDialog(
                    context: context,
                    barrierDismissible: false,
                    builder: (pCtx) {
                      progressCtx = pCtx;
                      return StatefulBuilder(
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
                      );
                    },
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
                    if (progressCtx != null && progressCtx!.mounted) {
                      Navigator.of(progressCtx!).pop();
                    }
                  }

                  if (mounted) {
                    _globalVersesCache.clear();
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
      onFontSizeChanged: (val) => setState(() { _globalTajwidCache.clear(); _arabicFontSize = val; }),
      onRasmChanged: (val) => setState(() { _globalTajwidCache.clear(); _rasmType = val; }),
      onTajwidChanged: (val) => setState(() { _globalTajwidCache.clear(); _tajwidEnabled = val; }),
      onLatinChanged: (val) => setState(() => _showLatin = val),
      onTranslationChanged: (val) => setState(() => _showTranslation = val),
      onReciterOrGuideUpdated: () => setState(() {
        _globalTajwidCache.clear();
      }),
    );
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _topBannerEntry?.remove();
    _topBannerEntry = null;
    QuranAudioService.instance.currentSurahId.removeListener(_onAudioSurahChanged);
    QuranAudioService.instance.currentVerse.removeListener(_onAudioVerseChanged);
    AppLang.currentCode.removeListener(_onAppLanguageChanged);
    _fastScrollHideTimer?.cancel();
    _verticalScrollLockTimer?.cancel();
    _blinkTimer?.cancel();

    _focusedVerseNotifier.dispose();
    _isFastScrollingNotifier.dispose();
    _rollingSurahNotifier.dispose();
    _isVerticalScrollingNotifier.dispose();
    _pageController.dispose();
    for (final ctrl in _pageScrollControllers.values) {
      ctrl.dispose();
    }
    _pageScrollControllers.clear();
    super.dispose();
  }

  void _goToNextSurah() {
    if (_isLoading || _currentSurah.id >= 114 || !_pageController.hasClients) return;
    _pageController.animateToPage(_currentSurah.id, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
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
    return n.abs().toString().split('').map((c) => ar[int.parse(c)]).join();
  }

  InlineSpan _buildAyahEndOrnament(int verseNum, Color inkColor, double fontSize) {
    final arNum = _toArabicDigits(verseNum);
    return TextSpan(
      text: ' \u06DD$arNum ',
      style: TextStyle(
        fontFamily: 'LPMQ',
        fontSize: fontSize * 0.96,
        color: inkColor,
        fontWeight: FontWeight.w500,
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

  Widget _buildLeftScrollbar({required ScrollController controller, required Widget child}) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scrollbar(
        controller: controller,
        interactive: true,
        thickness: 6.5,
        radius: const Radius.circular(8),
        child: Directionality(textDirection: TextDirection.ltr, child: child),
      ),
    );
  }

  List<InlineSpan> _getCachedTajwidSpans(int surahId, Verse v, TextStyle baseStyle, bool isDark) {
    final key = '$surahId:${v.verseNumber}:$_rasmType:$_tajwidEnabled:$isDark:${_arabicFontSize.round()}';
    final cached = _globalTajwidCache[key];
    if (cached != null) return cached;
    if (_globalTajwidCache.length >= 800) {
      _globalTajwidCache.remove(_globalTajwidCache.keys.first);
    }
    final built = TajwidHelper.buildTajwidSpans(_verseArabicSource(v), baseStyle, _tajwidEnabled);
    _globalTajwidCache[key] = built;
    return built;
  }

  Widget _buildMushafPageView(Surah pageSurahObj, List<Verse> pageVerses, bool isCurrentPage, Color primary, Color defaultArabicColor, int activeVerse, bool isDark) {
    final baseStyle = _rasmType == 'uthmani'
        ? TextStyle(fontFamily: 'UthmaniFont', fontFamilyFallback: const ['LPMQ'], fontSize: _arabicFontSize + 2, height: 2.15, fontWeight: FontWeight.w400, color: defaultArabicColor)
        : TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor);

    Widget buildVerseChunk(int start, int end, {bool attachBlockKey = false}) {
      final spans = <InlineSpan>[];
      for (int i = start; i < end; i++) {
        final v = pageVerses[i];
        final isAudioThis = isCurrentPage &&
            QuranAudioService.instance.isPlayerVisible.value &&
            QuranAudioService.instance.currentSurahId.value == pageSurahObj.id &&
            activeVerse == v.verseNumber;
        final isBlinking = isCurrentPage && _blinkVerseNumber == v.verseNumber && _blinkOn;
        final hlColor = isBlinking ? primary.withOpacity(0.28) : (isAudioThis ? primary.withOpacity(0.18) : null);

        final rawSpans = _getCachedTajwidSpans(pageSurahObj.id, v, baseStyle, isDark);
        if (hlColor == null) {
          spans.addAll(rawSpans);
          spans.add(_buildAyahEndOrnament(v.verseNumber, defaultArabicColor, _arabicFontSize));
        } else {
          final hlPaint = Paint()..color = hlColor;
          for (final sp in rawSpans) {
            if (sp is TextSpan) {
              spans.add(TextSpan(
                text: sp.text,
                style: (sp.style ?? baseStyle).copyWith(background: hlPaint),
              ));
            } else {
              spans.add(sp);
            }
          }
          final endOrn = _buildAyahEndOrnament(v.verseNumber, defaultArabicColor, _arabicFontSize);
          if (endOrn is TextSpan) {
            spans.add(TextSpan(
              text: endOrn.text,
              style: endOrn.style?.copyWith(background: hlPaint),
            ));
          } else {
            spans.add(endOrn);
          }
        }
      }
      return InkWell(
        key: start < pageVerses.length
            ? _keyForVerse(pageSurahObj.id, pageVerses[start].verseNumber)
            : null,
        onLongPress: isCurrentPage
            ? () {
                if (start < pageVerses.length) {
                  _focusedVerseNotifier.value = pageVerses[start].verseNumber;
                  _showVerseActions(pageVerses[start]);
                }
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Text.rich(
            TextSpan(children: spans),
            textAlign: TextAlign.right,
            textDirection: TextDirection.rtl,
          ),
        ),
      );
    }

    final int anchorIdx = (widget.fromPlaylist && isCurrentPage)
        ? (_playlistAnchorVerse - 1).clamp(0, math.max(0, pageVerses.length - 1)).toInt()
        : 0;

    final Widget listWidget;
    if (widget.fromPlaylist && isCurrentPage && anchorIdx > 0) {
      final centerKey = ValueKey('pl_center_${pageSurahObj.id}_$anchorIdx');
      listWidget = CustomScrollView(
        key: centerKey,
        controller: _controllerForSurah(pageSurahObj.id),
        physics: const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        center: centerKey,
        slivers: [
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (_, i) => i == anchorIdx
                  ? SurahHeaderCard(surah: pageSurahObj, arabicFontSize: _arabicFontSize)
                  : buildVerseChunk(anchorIdx - 1 - i, anchorIdx - i, attachBlockKey: true),
              childCount: anchorIdx + 1,
            ),
          ),
          SliverList(
            key: centerKey,
            delegate: SliverChildBuilderDelegate(
              (_, i) {
                final vIdx = anchorIdx + i;
                if (vIdx == pageVerses.length) return _buildNextSurahFooter(primary);
                return buildVerseChunk(vIdx, vIdx + 1, attachBlockKey: true);
              },
              childCount: (pageVerses.length - anchorIdx) + 1,
            ),
          ),
        ],
      );
    } else {
      const chunkSize = 1;
      final chunkCount = pageVerses.length;
      listWidget = ListView.builder(
        key: ValueKey('surah_mushaf_${pageSurahObj.id}_$_modeEpoch'),
        controller: _controllerForSurah(pageSurahObj.id),
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        cacheExtent: 1200,
        padding: const EdgeInsets.only(bottom: 120),
        itemCount: chunkCount + 2,
        itemBuilder: (context, index) {
          if (index == 0) return SurahHeaderCard(surah: pageSurahObj, arabicFontSize: _arabicFontSize);
          if (index == chunkCount + 1) return _buildNextSurahFooter(primary);
          final start = (index - 1) * chunkSize;
          final end = (start + chunkSize).clamp(0, pageVerses.length);
          return buildVerseChunk(start, end);
        },
      );
    }
    return _buildLeftScrollbar(controller: _controllerForSurah(pageSurahObj.id), child: listWidget);
  }
  Widget _buildSurahPageBody(int pageSurahId, Color primary, Color defaultArabicColor, int activeVerse, bool playing, bool isDark) {
    final isCurrentPage = pageSurahId == _currentSurah.id;
    final pageSurahObj = isCurrentPage
        ? _currentSurah
        : (_allSurahs.length >= pageSurahId && pageSurahId >= 1
            ? _allSurahs[pageSurahId - 1]
            : Surah(id: pageSurahId, nameArabic: '', nameLatin: 'Surah $pageSurahId', translationId: '', revelationPlace: 'Mekah', totalVerses: QuranAudioService.surahVerseCounts[(pageSurahId - 1).clamp(0, 113)]));
    final pageVerses = _globalVersesCache[pageSurahId] ?? (isCurrentPage ? _verses : <Verse>[]);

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
      return _buildMushafPageView(pageSurahObj, pageVerses, isCurrentPage, primary, defaultArabicColor, activeVerse, isDark);
    }
    final baseStyle = _rasmType == 'uthmani'
        ? TextStyle(fontFamily: 'UthmaniFont', fontFamilyFallback: const ['LPMQ'], fontSize: _arabicFontSize + 2, height: 2.15, fontWeight: FontWeight.w400, color: defaultArabicColor)
        : TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor);

    final listWidget = ListView.builder(
      key: ValueKey('surah_list_${pageSurahId}_$_modeEpoch'),
      controller: _controllerForSurah(pageSurahId),

      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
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
        final isPlayerActive = QuranAudioService.instance.isPlayerVisible.value;
        final altBg = isPlayerActive
            ? Colors.transparent
            : (verse.verseNumber.isEven ? (isDark ? Colors.white.withOpacity(0.03) : const Color(0xFFF2ECE0)) : Colors.transparent);
        final rowBg = isBlinking ? primary.withOpacity(0.25) : (isThisVerseActive ? primary.withOpacity(0.16) : altBg);

        return InkWell(
          key: _keyForVerse(pageSurahObj.id, verse.verseNumber),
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
    );

    return _buildLeftScrollbar(controller: _controllerForSurah(pageSurahId), child: listWidget);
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
              final activeSurahObj = (_allSurahs.length >= rollId && rollId >= 1)
                  ? _allSurahs[rollId - 1]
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
              final activeId = _currentSurah.id;
              int visibleNow = _focusedVerseNotifier.value;
              double bestTop = double.infinity;
              for (final entry in _verseKeys.entries) {
                final ctx = entry.value.currentContext;
                if (ctx != null) {
                  final box = ctx.findRenderObject() as RenderBox?;
                  if (box != null && box.hasSize) {
                    final dy = box.localToGlobal(Offset.zero).dy;
                    if (dy >= 48 && dy < bestTop) {
                      bestTop = dy;
                      visibleNow = entry.key;
                    }
                  }
                }
              }
              final savedVal = _savedFocusedVerses[activeId] ?? 1;
              final candidate = visibleNow > 1 ? visibleNow : savedVal;
              final lockedVerse = (audio.isPlayerVisible.value && audio.currentSurahId.value == activeId)
                  ? audio.currentVerse.value
                  : candidate;
              _isJumping = false;
              _savedFocusedVerses.clear();
              _savedScrollOffsets.clear();
              final otherIds = _pageScrollControllers.keys.where((k) => k != activeId).toList();
              for (final k in otherIds) {
                _pageScrollControllers.remove(k)?.dispose();
              }
              _savedFocusedVerses[activeId] = lockedVerse;
              _focusedVerseNotifier.value = lockedVerse;
              setState(() {
                _isPageMode = nextMode;
                _modeEpoch++;
              });
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _currentSurah.id == activeId) {
                  _focusedVerseNotifier.value = lockedVerse;
                  _jumpToFocusedVerse(withBlink: false);
                }
              });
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
            child: NotificationListener<ScrollNotification>(
              onNotification: (sn) {
                if (sn.metrics.axis == Axis.vertical && sn.depth == 1) {
                  if (sn is ScrollUpdateNotification) {
                    if (!_isVerticalScrollingNotifier.value) {
                      _isVerticalScrollingNotifier.value = true;
                    }
                    _verticalScrollLockTimer?.cancel();
                    _verticalScrollLockTimer = Timer(const Duration(milliseconds: 50), () {
                      if (mounted) _isVerticalScrollingNotifier.value = false;
                    });
                  } else if (sn is ScrollEndNotification) {
                    _verticalScrollLockTimer?.cancel();
                    _verticalScrollLockTimer = Timer(const Duration(milliseconds: 30), () {
                      if (mounted) _isVerticalScrollingNotifier.value = false;
                    });
                  }
                  return false;
                }
                if (sn.metrics.axis != Axis.horizontal || sn.depth != 0) return false;
                if (sn is ScrollEndNotification &&
                    !_isProgrammaticPageJump &&
                    _pageController.hasClients &&
                    _pageController.position.haveDimensions) {
                  final p = _pageController.page!;
                  if ((p - p.round()).abs() < 0.01) _commitSurah(p.round());
                }

                return false;
              },
              child: ValueListenableBuilder<bool>(
                valueListenable: _isVerticalScrollingNotifier,
                builder: (_, isVertScrolling, __) => PageView.builder(
                  controller: _pageController,
                  reverse: true,
                  pageSnapping: true,
                  allowImplicitScrolling: false,
                  dragStartBehavior: DragStartBehavior.start,
                  physics: (widget.fromPlaylist || isVertScrolling)
                      ? const NeverScrollableScrollPhysics()
                      : const _MushafPagePhysics(),
                  itemCount: 114,
                  onPageChanged: (pageIdx) {
                    final landedId = pageIdx + 1;
                    _rollingSurahNotifier.value = landedId;
                    if (landedId != _currentSurah.id) {
                      if (_scrollController.positions.length == 1) {
                        _savedScrollOffsets[_currentSurah.id] = _scrollController.offset;
                      }
                      if (_focusedVerseNotifier.value > 1 || !_savedFocusedVerses.containsKey(_currentSurah.id)) {
                        _savedFocusedVerses[_currentSurah.id] = _focusedVerseNotifier.value;
                      }
                      _focusedVerseNotifier.value = _savedFocusedVerses[landedId] ?? 1;
                    }
                  },
                  itemBuilder: (context, pageIdx) {
                    final pageSurahId = pageIdx + 1;
                    return _KeepAliveSurahPage(
                      key: ValueKey('keep_alive_surah_$pageSurahId'),
                      child: RepaintBoundary(
                        child: ValueListenableBuilder<int>(
                          valueListenable: QuranAudioService.instance.currentVerse,
                          builder: (_, activeVerse, __) => ValueListenableBuilder<bool>(
                            valueListenable: QuranAudioService.instance.isPlaying,
                            builder: (_, playing, __) => _buildSurahPageBody(pageSurahId, primary, defaultArabicColor, activeVerse, playing, isDark),
                          ),
                        ),
                      ),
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
              valueListenable: _isFastScrollingNotifier,
              builder: (_, isFast, __) => IgnorePointer(
                ignoring: !isFast,
                child: AnimatedOpacity(
                  opacity: isFast ? 1.0 : 0.0,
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
class _MushafPagePhysics extends PageScrollPhysics {
  const _MushafPagePhysics({super.parent});

  @override
  _MushafPagePhysics applyTo(ScrollPhysics? ancestor) {
    return _MushafPagePhysics(parent: buildParent(ancestor));
  }

  @override
  double? get dragStartDistanceMotionThreshold => 24.0;

  @override
  double get minFlingDistance => 18.0;

  @override
  SpringDescription get spring => const SpringDescription(mass: 0.3, stiffness: 520.0, damping: 40.0);
}
class _KeepAliveSurahPage extends StatefulWidget {
  final Widget child;
  const _KeepAliveSurahPage({super.key, required this.child});
  @override
  State<_KeepAliveSurahPage> createState() => _KeepAliveSurahPageState();
}

class _KeepAliveSurahPageState extends State<_KeepAliveSurahPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}


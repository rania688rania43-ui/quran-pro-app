import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/localization/app_lang.dart';
import '../../core/models/quran_models.dart';
import '../../core/utils/tajwid_helper.dart';
import '../audio_player/audio_service.dart';
import 'tajwid_settings_page.dart';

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
  Timer? _snapTimer;
  double _lastHorizontalPage = 0.0;
  double? _dragStartX;
  bool _isAutoSnapping = false;
  bool _isVerticalScrolling = false;
  final ScrollController _scrollController = ScrollController();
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
    _scrollController.addListener(_trackVisibleVerse);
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

  void _jumpToFocusedVerse({bool withBlink = true}) {
    final targetVerse = _focusedVerseNotifier.value;
    if (targetVerse <= 1) {
      _jumpToTopOfSurah();
      return;
    }
    _isJumping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 100));
      if (!mounted) return;

      for (int attempt = 0; attempt < 7; attempt++) {
        if (!mounted) break;
        final ctx = _verseKeys[targetVerse]?.currentContext;
        if (ctx != null) {
          await Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 220),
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

  Future<void> _loadVerses(Surah targetSurah, {int targetVerse = 1, bool shouldJump = true, bool showLoader = true}) async {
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
    _verseKeys.clear();
    for (final v in verses) {
      _verseKeys[v.verseNumber] = GlobalKey();
    }
    if (!mounted) return;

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
    int selectedSurahId = _currentSurah.id;
    int selectedVerse = 1;
    int selectedPage = 1;
    showDialog(
      context: context,
      builder: (ctx) => DefaultTabController(
        length: 3,
        child: StatefulBuilder(
          builder: (ctx, setDlgState) {
            final maxV = QuranAudioService.surahVerseCounts[selectedSurahId - 1];
            return AlertDialog(
              title: Text(AppLang.t('jump_to')),
              content: SizedBox(
                width: 300,
                height: 180,
                child: Column(children: [
                  TabBar(labelColor: _darkGreen, tabs: [Tab(text: AppLang.t('surah').toUpperCase()), Tab(text: AppLang.t('juz').toUpperCase()), Tab(text: AppLang.t('page').toUpperCase())]),
                  Expanded(
                    child: TabBarView(children: [
                      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        DropdownButton<int>(isExpanded: true, value: selectedSurahId, items: _allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}'))).toList(), onChanged: (val) => setDlgState(() { selectedSurahId = val ?? 1; selectedVerse = 1; })),
                        DropdownButton<int>(isExpanded: true, value: selectedVerse.clamp(1, maxV), items: List.generate(maxV, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('${AppLang.t('verses')} $v'))).toList(), onChanged: (val) => setDlgState(() => selectedVerse = val ?? 1)),
                      ]),
                      Center(
                        child: DropdownButton<int>(
                          value: 1,
                          items: List.generate(30, (i) => i + 1).map((j) => DropdownMenuItem(value: j, child: Text('${AppLang.t('juz')} $j'))).toList(),
                          onChanged: (juz) { Navigator.pop(ctx); final sId = ((juz ?? 1) * 3).clamp(1, 114); _loadVerses(_allSurahs.firstWhere((s) => s.id == sId, orElse: () => _currentSurah), targetVerse: 1); },
                        ),
                      ),
                      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        DropdownButton<int>(isExpanded: true, value: selectedPage, items: List.generate(604, (i) => i + 1).map((p) => DropdownMenuItem(value: p, child: Text('${AppLang.t('page')} $p'))).toList(), onChanged: (p) => setDlgState(() => selectedPage = p ?? 1)),
                        ElevatedButton(onPressed: () { Navigator.pop(ctx); final sId = ((selectedPage / 604) * 114).ceil().clamp(1, 114); _loadVerses(_allSurahs.firstWhere((s) => s.id == sId, orElse: () => _currentSurah), targetVerse: 1); }, child: const Text('OK')),
                      ]),
                    ]),
                  ),
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
                ElevatedButton(onPressed: () { Navigator.pop(ctx); _loadVerses(_allSurahs.firstWhere((s) => s.id == selectedSurahId, orElse: () => _currentSurah), targetVerse: selectedVerse); }, child: const Text('OK')),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showAudioGearPopup() {
    final audio = QuranAudioService.instance;
    final brand = Theme.of(context).primaryColor;
    final bool isFromPlaylist = widget.fromPlaylist || audio.activePlaylistTitle.value != null;
    int fromSurah = audio.rangeStartSurah.value;
    int fromVerse = audio.rangeStartVerse.value.clamp(1, QuranAudioService.surahVerseCounts[fromSurah - 1]);
    int toSurah = audio.rangeEndSurah.value;
    int toVerse = audio.rangeEndVerse.value.clamp(1, QuranAudioService.surahVerseCounts[toSurah - 1]);
    int perAyah = audio.repeatTarget.value;
    int overallRep = isFromPlaylist ? audio.playlistRepeatTarget.value : audio.overallRepeatTarget.value;
    double speed = audio.playbackSpeed.value;
    final double initialSpeed = speed;

    const repItems = [
      {'label': '1 x', 'val': 1},
      {'label': '2 x', 'val': 2},
      {'label': '3 x', 'val': 3},
      {'label': '4 x', 'val': 4},
      {'label': '5 x', 'val': 5},
      {'label': '∞', 'val': 0},
    ];
    const speedItems = [
      {'label': 'Lambat', 'val': 0.75},
      {'label': 'Agak Lambat', 'val': 0.9},
      {'label': 'Normal', 'val': 1.0},
      {'label': 'Agak Cepat', 'val': 1.25},
      {'label': 'Cepat', 'val': 1.5},
    ];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final maxFrom = QuranAudioService.surahVerseCounts[fromSurah - 1];
          final maxTo = QuranAudioService.surahVerseCounts[toSurah - 1];
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Text('Atur Pengulangan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (!isFromPlaylist) ...[
                    const Text('Dari', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                    Row(children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButton<int>(
                          isExpanded: true,
                          underline: const SizedBox.shrink(),
                          value: fromSurah,
                          style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                          items: _allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}', overflow: TextOverflow.ellipsis))).toList(),
                          onChanged: (v) => setDlgState(() { fromSurah = v ?? 1; fromVerse = 1; }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<int>(
                        underline: const SizedBox.shrink(),
                        value: fromVerse.clamp(1, maxFrom),
                        style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                        items: List.generate(maxFrom, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(),
                        onChanged: (v) => setDlgState(() => fromVerse = v ?? 1),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    const Text('Sampai', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                    Row(children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButton<int>(
                          isExpanded: true,
                          underline: const SizedBox.shrink(),
                          value: toSurah,
                          style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                          items: _allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}', overflow: TextOverflow.ellipsis))).toList(),
                          onChanged: (v) => setDlgState(() { toSurah = v ?? 114; toVerse = QuranAudioService.surahVerseCounts[toSurah - 1]; }),
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<int>(
                        underline: const SizedBox.shrink(),
                        value: toVerse.clamp(1, maxTo),
                        style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                        items: List.generate(maxTo, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(),
                        onChanged: (v) => setDlgState(() => toVerse = v ?? maxTo),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('Ulangi Per-ayat', style: TextStyle(fontSize: 13.5)),
                      DropdownButton<int>(
                        underline: const SizedBox.shrink(),
                        value: perAyah,
                        style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                        items: repItems.map((e) => DropdownMenuItem(value: e['val'] as int, child: Text(e['label'] as String))).toList(),
                        onChanged: (v) => setDlgState(() => perAyah = v ?? 1),
                      ),
                    ]),
                  ],
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Ulangi Keseluruhan', style: TextStyle(fontSize: 13.5)),
                    DropdownButton<int>(
                      underline: const SizedBox.shrink(),
                      value: overallRep,
                      style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                      items: repItems.map((e) => DropdownMenuItem(value: e['val'] as int, child: Text(e['label'] as String))).toList(),
                      onChanged: (v) => setDlgState(() => overallRep = v ?? 0),
                    ),
                  ]),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Kecepatan Suara', style: TextStyle(fontSize: 13.5)),
                    DropdownButton<double>(
                      underline: const SizedBox.shrink(),
                      value: speedItems.any((e) => e['val'] == speed) ? speed : 1.0,
                      style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                      items: speedItems.map((e) => DropdownMenuItem(value: e['val'] as double, child: Text(e['label'] as String))).toList(),
                      onChanged: (v) async {
                        final nextSpeed = v ?? 1.0;
                        setDlgState(() => speed = nextSpeed);
                        await audio.setSpeed(nextSpeed);
                      },
                    ),
                  ]),
                ]),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  await audio.setSpeed(initialSpeed);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(AppLang.t('cancel'), style: TextStyle(color: brand, fontWeight: FontWeight.bold)),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  if (isFromPlaylist) {
                    audio.playlistRepeatTarget.value = overallRep;
                    await audio.setSpeed(speed);
                  } else {
                    await audio.applyRepeatSettings(
                      startSurah: fromSurah,
                      startVerse: fromVerse,
                      endSurah: toSurah,
                      endVerse: toVerse,
                      perAyahRepeat: perAyah,
                      overallRepeat: overallRep,
                      speed: speed,
                    );
                  }
                },
                child: Text('OK', style: TextStyle(color: brand, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showVerseActions(Verse verse) {
    final isBookmarked = _bookmarks.contains('${_currentSurah.id}:${verse.verseNumber}');
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text('QS. ${_currentSurah.nameLatin} : ${verse.verseNumber}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.play_arrow_rounded), title: const Text('Play Audio'), onTap: () { Navigator.pop(context); QuranAudioService.instance.playSurahFromVerse(_currentSurah.id, verse.verseNumber); }),
          ListTile(
            leading: const Icon(Icons.copy_rounded),
            title: const Text('Copy'),
            onTap: () {
              Navigator.pop(context);
              Clipboard.setData(ClipboardData(text: '${verse.textUthmani}\n${verse.translationId} (QS. ${_currentSurah.nameLatin}: ${verse.verseNumber})'));
              final code = AppLang.currentCode.value;
              final msg = (code == 'id' || code == 'ms')
                  ? 'Ayat berhasil disalin • ${_currentSurah.nameLatin} : ${verse.verseNumber}'
                  : (code == 'ar' ? 'تم نسخ الآية • ${_currentSurah.nameLatin} : ${verse.verseNumber}' : 'Verse copied • ${_currentSurah.nameLatin} : ${verse.verseNumber}');
              _showSavedFeedback(msg);
            },
          ),
          ListTile(leading: Icon(isBookmarked ? Icons.bookmark_remove : Icons.bookmark_add_outlined), title: Text(AppLang.t('tab_bookmark')), onTap: () { Navigator.pop(context); _toggleBookmark(verse.verseNumber); }),
          ListTile(leading: const Icon(Icons.push_pin_outlined), title: Text(AppLang.t('last_read')), onTap: () { Navigator.pop(context); _saveLastRead(verse.verseNumber, notify: true); }),
        ]),
      ),
    );
  }
  Future<void> _updateArabicFontSize(double newVal, void Function(void Function()) setModalState) async {
    final clamped = newVal.clamp(20.0, 42.0);
    _tajwidSpansCache.clear();
    setModalState(() => _arabicFontSize = clamped);
    setState(() => _arabicFontSize = clamped);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('arabic_font_size', clamped);
  }

  void _showReadingSettings() {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(AppLang.t('reading_settings'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          content: SizedBox(
            width: 320,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(AppLang.t('arabic_size'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                Row(children: [
                  IconButton(icon: const Icon(Icons.chevron_left_rounded), onPressed: () => _updateArabicFontSize(_arabicFontSize - 2, setModalState)),
                  Expanded(child: Slider(value: _arabicFontSize, min: 20, max: 42, divisions: 11, onChanged: (val) => _updateArabicFontSize(val, setModalState))),
                  Text('${_arabicFontSize.round()}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.chevron_right_rounded), onPressed: () => _updateArabicFontSize(_arabicFontSize + 2, setModalState)),
                ]),
                const SizedBox(height: 8),
                Text(AppLang.t('rasm_type'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  value: _rasmType,
                  decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                  items: const [DropdownMenuItem(value: 'indopak', child: Text('IndoPak')), DropdownMenuItem(value: 'uthmani', child: Text('Utsmani (Madinah)'))],
                  onChanged: (v) async { if (v != null) { _tajwidSpansCache.clear(); setModalState(() => _rasmType = v); setState(() => _rasmType = v); final prefs = await SharedPreferences.getInstance(); await prefs.setString('rasm_type', v); } },
                ),
                const SizedBox(height: 12),
                Text(AppLang.t('reciter'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  value: QuranAudioService.instance.selectedReciter.value.id,
                  isExpanded: true,
                  decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                  items: QuranAudioService.reciters.map((r) => DropdownMenuItem(value: r.id, child: Text(r.name, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (id) async {
                    final rec = QuranAudioService.reciters.firstWhere((r) => r.id == id);
                    await QuranAudioService.instance.setReciter(rec);
                    setModalState(() {});
                    setState(() {});
                  },
                ),
                const SizedBox(height: 6),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(AppLang.t('tajwid_color'), style: const TextStyle(fontSize: 13.5)), value: _tajwidEnabled, onChanged: (val) async { _tajwidSpansCache.clear(); setModalState(() => _tajwidEnabled = val); setState(() => _tajwidEnabled = val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('tajwid_enabled', val); }),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.color_lens_outlined),
                  title: Text(AppLang.t('tajwid_guide'), style: const TextStyle(fontSize: 13)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const TajwidSettingsPage())).then((_) => setState(() {})); },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLang.t('show_latin'), style: TextStyle(fontSize: 13.5, color: _isPageMode ? Colors.grey : null)),
                  subtitle: _isPageMode ? const Text('Nonaktif saat di Mode Mushaf', style: TextStyle(fontSize: 11, color: Colors.grey)) : null,
                  value: _showLatin,
                  onChanged: _isPageMode ? null : (val) async { setModalState(() => _showLatin = val); setState(() => _showLatin = val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('show_latin', val); },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(AppLang.t('show_translation'), style: TextStyle(fontSize: 13.5, color: _isPageMode ? Colors.grey : null)),
                  subtitle: _isPageMode ? const Text('Nonaktif saat di Mode Mushaf', style: TextStyle(fontSize: 11, color: Colors.grey)) : null,
                  value: _showTranslation,
                  onChanged: _isPageMode ? null : (val) async { setModalState(() => _showTranslation = val); setState(() => _showTranslation = val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('show_translation', val); },
                ),
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(AppLang.t('close')))],
        ),
      ),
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
    _snapTimer?.cancel();
    _focusedVerseNotifier.dispose();
    _isFastScrollingNotifier.dispose();
    _rollingSurahNotifier.dispose();
    _isSurahRollingNotifier.dispose();
    _pageController.dispose();
    _scrollController.dispose();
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
  static const List<String> _vocalizedSurahNames = [
    'الْفَاتِحَةِ', 'الْبَقَرَةِ', 'اٰلِ عِمْرٰنَ', 'النِّسَاۤءِ', 'الْمَاۤئِدَةِ', 'الْاَنْعَامِ', 'الْاَعْرَافِ', 'الْاَنْفَالِ', 'التَّوْبَةِ', 'يُوْنُسَ',
    'هُوْدٍ', 'يُوْسُفَ', 'الرَّعْدِ', 'اِبْرٰهِيْمَ', 'الْحِجْرِ', 'النَّحْلِ', 'الْاِسْرَاۤءِ', 'الْكَهْفِ', 'مَرْيَمَ', 'طٰهٰ',
    'الْاَنْبِيَاۤءِ', 'الْحَجِّ', 'الْمُؤْمِنُوْنَ', 'النُّوْرِ', 'الْفُرْقَانِ', 'الشُّعَرَاۤءِ', 'النَّمْلِ', 'الْقَصَصِ', 'الْعَنْكَبُوْتِ', 'الرُّوْمِ',
    'لُقْمٰنَ', 'السَّجْدَةِ', 'الْاَحْزَابِ', 'سَبَاٍ', 'فَاطِرٍ', 'يٰسۤ', 'الصّٰۤفّٰتِ', 'صۤ', 'الزُّمَرِ', 'غَافِرٍ',
    'فُصِّلَتْ', 'الشُّوْرٰى', 'الزُّخْرُفِ', 'الدُّخَانِ', 'الْجَاثِيَةِ', 'الْاَحْقَافِ', 'مُحَمَّدٍ', 'الْفَتْحِ', 'الْحُجُرٰتِ', 'قۤ',
    'الذّٰرِيٰتِ', 'الطُّوْرِ', 'النَّجْمِ', 'الْقَمَرِ', 'الرَّحْمٰنِ', 'الْوَاقِعَةِ', 'الْحَدِيْدِ', 'الْمُجَادَلَةِ', 'الْحَشْرِ', 'الْمُمْتَحَنَةِ',
    'الصَّفِّ', 'الْجُمُعَةِ', 'الْمُنٰفِقُوْنَ', 'التَّغَابُنِ', 'الطَّلَاقِ', 'التَّحْرِيْمِ', 'الْمُلْكِ', 'الْقَلَمِ', 'الْحَاۤقَّةِ', 'الْمَعَارِجِ',
    'نُوْحٍ', 'الْجِنِّ', 'الْمُزَّمِّلِ', 'الْمُدَّثِّرِ', 'الْقِيٰمَةِ', 'الْاِنْسَانِ', 'الْمُرْسَلٰتِ', 'النَّبَاِ', 'النّٰزِعٰتِ', 'عَبَسَ',
    'التَّكْوِيْرِ', 'الْاِنْفِطَارِ', 'الْمُطَفِّفِيْنَ', 'الْاِنْشِقَاقِ', 'الْبُرُوْجِ', 'الطَّارِقِ', 'الْاَعْلٰى', 'الْغَاشِيَةِ', 'الْفَجْرِ', 'الْبَلَدِ',
    'الشَّمْسِ', 'الَّيْلِ', 'الضُّحٰى', 'الشَّرْحِ', 'التِّيْنِ', 'الْعَلَقِ', 'الْقَدْرِ', 'الْبَيِّنَةِ', 'الزَّلْزَلَةِ', 'الْعٰدِيٰتِ',
    'الْقَارِعَةِ', 'التَّكَاثُرِ', 'الْعَصْرِ', 'الْهُمَزَةِ', 'الْفِيْلِ', 'قُرَيْشٍ', 'الْمَاعُوْنِ', 'الْكَوْثَرِ', 'الْكٰفِرُوْنَ', 'النَّصْرِ',
    'اللَّهَبِ', 'الْاِخْلَاصِ', 'الْفَلَقِ', 'النَّاسِ',
  ];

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
  BoxDecoration _surahHeaderDecoration(int surahId, Color primary, bool isDark) {
    final variant = surahId % 4;
    if (isDark) {
      const darkTints = [
        Color(0xFF1A1D19),
        Color(0xFF1E1D19),
        Color(0xFF181C1C),
        Color(0xFF211E1A),
      ];
      return BoxDecoration(
        color: darkTints[variant],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12, width: 1),
      );
    }
    final lightTints = [
      primary.withOpacity(0.11),
      const Color(0xFFE7DFC9).withOpacity(0.65),
      const Color(0xFFDCE5DB).withOpacity(0.75),
      const Color(0xFFEDE2D2).withOpacity(0.70),
    ];
    return BoxDecoration(
      color: lightTints[variant],
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: primary.withOpacity(0.18), width: 1),
    );
  }

  Widget _buildSurahHeader() {
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showBasmalah = _currentSurah.id != 1 && _currentSurah.id != 9;
    final vocalizedTitle = (_currentSurah.id >= 1 && _currentSurah.id <= 114) ? _vocalizedSurahNames[_currentSurah.id - 1] : _currentSurah.nameArabic;
    final headerBaseSize = _arabicFontSize > 28.0 ? 28.0 : _arabicFontSize;
    final titleColor = isDark ? const Color(0xFFF2EFE9) : primary;
    final subColor = isDark ? Colors.white70 : const Color(0xFF4A5550);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: _surahHeaderDecoration(_currentSurah.id, primary, isDark),
      child: Column(children: [
        Text(
          vocalizedTitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'LPMQ', fontSize: headerBaseSize + 8, color: titleColor, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 2),
        Text(
          AppLang.currentCode.value == 'id' ? '${_currentSurah.nameLatin} • ${_currentSurah.translationId}' : _currentSurah.nameLatin,
          textAlign: TextAlign.center,
          style: TextStyle(color: titleColor, fontSize: 15.5, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(
          '${_currentSurah.revelationPlace.toUpperCase()} • ${_currentSurah.totalVerses} ${AppLang.t('verses').toUpperCase()}',
          textAlign: TextAlign.center,
          style: TextStyle(color: subColor, fontSize: 11, letterSpacing: 0.6),
        ),
        if (showBasmalah) ...[
          const SizedBox(height: 8),
          Text(
            'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'LPMQ', fontSize: headerBaseSize + 2, color: titleColor, fontWeight: FontWeight.w400),
          ),
        ],
      ]),
    );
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

    const chunkSize = 5;
    final chunkCount = (_verses.length / chunkSize).ceil();

    return _buildLeftScrollbar(
      child: ListView.builder(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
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
            TapGestureRecognizer? tap;
            if (!isRollingNow) {
              tap = TapGestureRecognizer()..onTap = () {
                _focusedVerseNotifier.value = v.verseNumber;
                _showVerseActions(v);
              };
              _tapRecognizers.add(tap);

              spans.add(WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: SizedBox(key: _verseKeys[v.verseNumber], width: 0, height: 0),
              ));
            }
            final rawSpans = _getCachedTajwidSpans(_currentSurah.id, v, baseStyle, isDark);
            for (final sp in rawSpans) {
              if (sp is TextSpan) {
                spans.add(TextSpan(
                  text: sp.text,
                  style: hlColor != null ? (sp.style ?? baseStyle).copyWith(backgroundColor: hlColor) : sp.style,
                  recognizer: tap,
                ));
              } else {
                spans.add(sp);
              }
            }
            spans.add(_buildAyahEndOrnament(v.verseNumber, defaultArabicColor, _arabicFontSize));
          }

          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text.rich(
              TextSpan(children: spans),
              textAlign: TextAlign.right,
              textDirection: TextDirection.rtl,
            ),
          );
        },
      ),
    );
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
      final showBasmalah = pageSurahObj.id != 1 && pageSurahObj.id != 9;
      final vocalizedTitle = (pageSurahObj.id >= 1 && pageSurahObj.id <= 114) ? _vocalizedSurahNames[pageSurahObj.id - 1] : pageSurahObj.nameArabic;
      final headerBaseSize = _arabicFontSize > 28.0 ? 28.0 : _arabicFontSize;
      final titleColor = isDark ? const Color(0xFFF2EFE9) : primary;
      final subColor = isDark ? Colors.white70 : const Color(0xFF4A5550);
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: _surahHeaderDecoration(pageSurahObj.id, primary, isDark),
        child: Column(children: [
          Text(vocalizedTitle, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'LPMQ', fontSize: headerBaseSize + 8, color: titleColor, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          Text(AppLang.currentCode.value == 'id' ? '${pageSurahObj.nameLatin} • ${pageSurahObj.translationId}' : pageSurahObj.nameLatin, textAlign: TextAlign.center, style: TextStyle(color: titleColor, fontSize: 15.5, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text('${pageSurahObj.revelationPlace.toUpperCase()} • ${pageSurahObj.totalVerses} ${AppLang.t('verses').toUpperCase()}', textAlign: TextAlign.center, style: TextStyle(color: subColor, fontSize: 11, letterSpacing: 0.6)),
          if (showBasmalah) ...[
            const SizedBox(height: 8),
            Text('بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'LPMQ', fontSize: headerBaseSize + 2, color: titleColor, fontWeight: FontWeight.w400)),
          ],
        ]),
      );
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
    if (_isPageMode && isCurrentPage) {
      return _buildMushafPageView(primary, defaultArabicColor, activeVerse, isDark);
    }

    if (_isPageMode && !isCurrentPage) {
      final baseStyle = _rasmType == 'uthmani'
          ? TextStyle(fontFamily: 'UthmaniFont', fontFamilyFallback: const ['LPMQ'], fontSize: _arabicFontSize + 2, height: 2.15, fontWeight: FontWeight.w400, color: defaultArabicColor)
          : TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor);
      final previewCount = pageVerses.length > 6 ? 6 : pageVerses.length;
      final previewSpans = <InlineSpan>[];
      for (int i = 0; i < previewCount; i++) {
        final v = pageVerses[i];
        previewSpans.addAll(_getCachedTajwidSpans(pageSurahObj.id, v, baseStyle, isDark));
        previewSpans.add(TextSpan(text: ' ﴿${_toArabicDigits(v.verseNumber)}﴾ ', style: baseStyle));
      }
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          buildOtherHeader(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Text.rich(TextSpan(children: previewSpans), textAlign: TextAlign.right, textDirection: TextDirection.rtl),
          ),
        ],
      );
    }

    final microStroke = [Shadow(color: defaultArabicColor, blurRadius: 0.35, offset: const Offset(0.22, 0.22))];
    final baseStyle = _rasmType == 'uthmani'
        ? TextStyle(fontFamily: 'UthmaniFont', fontFamilyFallback: const ['LPMQ'], fontSize: _arabicFontSize + 2, height: 2.15, fontWeight: FontWeight.w400, color: defaultArabicColor, shadows: microStroke)
        : TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor, shadows: microStroke);

    final listWidget = ListView.builder(
      controller: isCurrentPage ? _scrollController : null,
      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
      cacheExtent: 900,
      padding: const EdgeInsets.only(bottom: 120),
      itemCount: pageVerses.length + 2,
      itemBuilder: (context, index) {
        if (index == 0) {
          if (isCurrentPage) return _buildSurahHeader();
          final showBasmalah = pageSurahObj.id != 1 && pageSurahObj.id != 9;
          final vocalizedTitle = (pageSurahObj.id >= 1 && pageSurahObj.id <= 114) ? _vocalizedSurahNames[pageSurahObj.id - 1] : pageSurahObj.nameArabic;
          final headerBaseSize = _arabicFontSize > 28.0 ? 28.0 : _arabicFontSize;
          final titleColor = isDark ? const Color(0xFFF2EFE9) : primary;
          final subColor = isDark ? Colors.white70 : const Color(0xFF4A5550);
          return Container(
            margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: _surahHeaderDecoration(pageSurahObj.id, primary, isDark),
            child: Column(children: [
              Text(vocalizedTitle, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'LPMQ', fontSize: headerBaseSize + 8, color: titleColor, fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(AppLang.currentCode.value == 'id' ? '${pageSurahObj.nameLatin} • ${pageSurahObj.translationId}' : pageSurahObj.nameLatin, textAlign: TextAlign.center, style: TextStyle(color: titleColor, fontSize: 15.5, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text('${pageSurahObj.revelationPlace.toUpperCase()} • ${pageSurahObj.totalVerses} ${AppLang.t('verses').toUpperCase()}', textAlign: TextAlign.center, style: TextStyle(color: subColor, fontSize: 11, letterSpacing: 0.6)),
              if (showBasmalah) ...[
                const SizedBox(height: 8),
                Text('بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'LPMQ', fontSize: headerBaseSize + 2, color: titleColor, fontWeight: FontWeight.w400)),
              ],
            ]),
          );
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
                        ? _VerseEqualizerBars(isPlaying: isThisVersePlaying, color: Colors.white)
                        : Icon(Icons.play_arrow_rounded, color: isDark ? const Color(0xFFE0E0E0) : primary, size: 21),
                  ),
                ),
                const Spacer(),
                if (isLastRead) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.push_pin_rounded, color: isDark ? const Color(0xFFE0E0E0) : primary, size: 20)),
                if (isBookmarked) IconButton(icon: const Icon(Icons.bookmark, color: Colors.orange), onPressed: () => _toggleBookmark(verse.verseNumber)),
              ]),
              const SizedBox(height: 8),
              RichText(textAlign: TextAlign.right, textDirection: TextDirection.rtl, text: TextSpan(children: [...TajwidHelper.buildTajwidSpans(_verseArabicSource(verse), baseStyle, _tajwidEnabled), _buildAyahEndOrnament(verse.verseNumber, defaultArabicColor, _arabicFontSize)])),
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
            child: NotificationListener<ScrollNotification>(
              onNotification: (sn) {
                if (sn.metrics.axis != Axis.horizontal) return false;
                if (sn is ScrollStartNotification) {
                  _dragStartX = sn.dragDetails?.globalPosition.dx;
                } else if (sn is ScrollUpdateNotification && _pageController.hasClients && _pageController.position.haveDimensions) {
                  if (sn.dragDetails != null) {
                    _dragStartX ??= sn.dragDetails!.globalPosition.dx;
                    _lastHorizontalPage = sn.dragDetails!.globalPosition.dx;
                  }
                  final p = _pageController.page ?? (_currentSurah.id - 1).toDouble();
                  final curSurahRoll = (p.round() + 1).clamp(1, 114);
                  if (_rollingSurahNotifier.value != curSurahRoll) {
                    _rollingSurahNotifier.value = curSurahRoll;
                  }
                  if (!_isSurahRollingNotifier.value) {
                    _isSurahRollingNotifier.value = true;
                  }
                  _surahPillHideTimer?.cancel();
                  _surahPillHideTimer = Timer(const Duration(milliseconds: 450), () {
                    if (mounted) {
                      _isSurahRollingNotifier.value = false;
                      if (_isPageMode) setState(() {});
                    }
                  });
                } else if (sn is ScrollEndNotification && mounted && _pageController.hasClients && _pageController.position.haveDimensions) {
                  final p = _pageController.page ?? (_currentSurah.id - 1).toDouble();
                  final startPage = (_currentSurah.id - 1).toDouble();
                  final movedPages = p - startPage;
                  final screenW = MediaQuery.of(context).size.width;
                  final dragDist = _dragStartX != null ? (_lastHorizontalPage - _dragStartX!).abs() : 0.0;
                  _dragStartX = null;

                  int targetPage = p.round().clamp(0, 113);
                  if (movedPages.abs() > 0.04) {
                    final dir = movedPages > 0 ? 1 : -1;
                    final ratio = screenW > 0 ? (dragDist / screenW) : 0.0;
                    int step = 1;
                    if (ratio > 0.65) {
                      step = 15;
                    } else if (ratio >= 0.35) {
                      step = 5;
                    }
                    targetPage = ((_currentSurah.id - 1) + (dir * step)).clamp(0, 113);
                  }

                  if ((p - targetPage).abs() > 0.005) {
                    _pageController.animateToPage(
                      targetPage,
                      duration: Duration(milliseconds: (targetPage - p).abs() > 2 ? 320 : 180),
                      curve: Curves.easeOutCubic,
                    );
                  } else {
                  final p = _pageController.page ?? (_currentSurah.id - 1).toDouble();
                  final targetPage = p.round().clamp(0, 113);
                  if ((p - targetPage).abs() > 0.005) {
                    _pageController.animateToPage(
                      targetPage,
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOutCubic,
                    );
                  } else {
                    final landedId = targetPage + 1;
                    _rollingSurahNotifier.value = landedId;
                    if (landedId != _currentSurah.id && _allSurahs.isNotEmpty) {
                      final oldId = _currentSurah.id;
                      if (_scrollController.hasClients) {
                        _savedScrollOffsets[oldId] = _scrollController.offset;
                      }
                      _savedFocusedVerses[oldId] = _focusedVerseNotifier.value;

                      final landedObj = _allSurahs.firstWhere((s) => s.id == landedId, orElse: () => _currentSurah);
                      final instantVerses = _versesCache[landedId];
                      final restoredVerse = _savedFocusedVerses[landedId] ?? 1;
                      final restoredOffset = _savedScrollOffsets[landedId] ?? 0.0;

                      setState(() {
                        _currentSurah = landedObj;
                        _isJumping = false;
                        if (instantVerses != null) {
                          _verses = instantVerses;
                          _isLoading = false;
                        }
                      });
                      _focusedVerseNotifier.value = restoredVerse;

                      if (instantVerses != null) {
                        _verseKeys.clear();
                        for (final v in instantVerses) {
                          _verseKeys[v.verseNumber] = GlobalKey();
                        }
                        if (_scrollController.hasClients && restoredOffset > 0.0) {
                          final maxExt = _scrollController.position.maxScrollExtent;
                          _scrollController.jumpTo(restoredOffset.clamp(0.0, maxExt));
                        }
                      } else {
                        _loadVerses(landedObj, targetVerse: restoredVerse, shouldJump: false, showLoader: false);
                      }
                    }
                    _prefetchSurah(landedId - 1);
                    _prefetchSurah(landedId + 1);
                  }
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
                    : const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                itemCount: 114,
                onPageChanged: (pageIdx) {
                  _rollingSurahNotifier.value = pageIdx + 1;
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
                      final angle = -clamped * (math.pi / 2.0);
                      return Transform(
                        alignment: isLeavingLeft ? Alignment.centerLeft : Alignment.centerRight,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0016)
                          ..rotateY(angle),
                        child: child,
                      );
                    },
                  );
                },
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
            child: ValueListenableBuilder<bool>(
              valueListenable: QuranAudioService.instance.isPlayerVisible,
              builder: (_, visible, __) => ValueListenableBuilder<int>(
                valueListenable: QuranAudioService.instance.currentSurahId,
                builder: (_, playingSurahId, __) {
                  if (!visible || playingSurahId == _currentSurah.id) {
                    return const SizedBox.shrink();
                  }
                  final playingSurahObj = _allSurahs.firstWhere(
                    (s) => s.id == playingSurahId,
                    orElse: () => Surah(id: playingSurahId, nameArabic: '', nameLatin: 'Surah $playingSurahId', translationId: '', revelationPlace: 'Mekah', totalVerses: 286),
                  );
                  return Material(
                    elevation: 5,
                    borderRadius: BorderRadius.circular(14),
                    color: isDark ? const Color(0xFF222222) : primary,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () {
                        final activeV = QuranAudioService.instance.currentVerse.value;
                        _loadVerses(playingSurahObj, targetVerse: activeV);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(
                          children: [
                            const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ValueListenableBuilder<int>(
                                valueListenable: QuranAudioService.instance.currentVerse,
                                builder: (_, vNum, __) => Text(
                                  'QS. ${playingSurahObj.nameLatin} : $vNum • ${QuranAudioService.instance.selectedReciter.value.name}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ),
                            ),
                            ValueListenableBuilder<bool>(
                              valueListenable: QuranAudioService.instance.isPlaying,
                              builder: (_, playing, __) => IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 22),
                                onPressed: QuranAudioService.instance.togglePlayPause,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              icon: const Icon(Icons.stop_rounded, color: Colors.white, size: 20),
                              onPressed: QuranAudioService.instance.stop,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: ValueListenableBuilder<bool>(

        valueListenable: QuranAudioService.instance.isPlayerVisible,
        builder: (_, visible, __) {
          if (!visible) return const SizedBox.shrink();
          final playingSurahId = QuranAudioService.instance.currentSurahId.value;
          final playingSurahObj = _allSurahs.firstWhere((s) => s.id == playingSurahId, orElse: () => _currentSurah);
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, -2))]),
            child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
              ValueListenableBuilder<String?>(
                valueListenable: QuranAudioService.instance.downloadStatus,
                builder: (_, dl, __) => dl == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: primary)), const SizedBox(width: 6), Text(dl, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primary))])),
              ),
              InkWell(
                onTap: () {
                  final activeV = QuranAudioService.instance.currentVerse.value;
                  if (playingSurahId != _currentSurah.id) {
                    _loadVerses(playingSurahObj, targetVerse: activeV);
                  } else {
                    _focusedVerseNotifier.value = activeV;
                    _jumpToFocusedVerse(withBlink: true);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: ValueListenableBuilder<int>(
                    valueListenable: QuranAudioService.instance.currentVerse,
                    builder: (_, vNum, __) => Text('QS. ${playingSurahObj.nameLatin} : $vNum • ${QuranAudioService.instance.selectedReciter.value.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12)),
                  ),
                ),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                IconButton(icon: Icon(Icons.settings_rounded, color: primary, size: 22), onPressed: _showAudioGearPopup),
                IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: QuranAudioService.instance.skipToPrevious),
                ValueListenableBuilder<bool>(valueListenable: QuranAudioService.instance.isPlaying, builder: (_, playing, __) => IconButton(iconSize: 36, icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded, color: primary), onPressed: QuranAudioService.instance.togglePlayPause)),
                IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: QuranAudioService.instance.skipToNext),
                IconButton(icon: const Icon(Icons.stop_rounded), onPressed: QuranAudioService.instance.stop),
              ]),
            ])),
          );
        },
      ),
    );
  }
}
class _VerseEqualizerBars extends StatefulWidget {
  final bool isPlaying;
  final Color color;
  const _VerseEqualizerBars({required this.isPlaying, required this.color});

  @override
  State<_VerseEqualizerBars> createState() => _VerseEqualizerBarsState();
}

class _VerseEqualizerBarsState extends State<_VerseEqualizerBars> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
    if (widget.isPlaying) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _VerseEqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.isPlaying && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) {
        final t = _ctrl.value * 2 * math.pi;
        final h1 = widget.isPlaying ? 5.5 + 8.0 * ((math.sin(t) + 1) / 2) : 6.5;
        final h2 = widget.isPlaying ? 5.5 + 8.0 * ((math.sin(t + 2.1) + 1) / 2) : 11.0;
        final h3 = widget.isPlaying ? 5.5 + 8.0 * ((math.sin(t + 4.2) + 1) / 2) : 8.5;
        return SizedBox(
          width: 16,
          height: 16,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(width: 2.8, height: h1, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 2.8, height: h2, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 2.8, height: h3, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
            ],
          ),
        );
      },
    );
  }
}
class _CubeWheelPhysics extends ScrollPhysics {
  const _CubeWheelPhysics({super.parent});

  @override
  _CubeWheelPhysics applyTo(ScrollPhysics? ancestor) {
    return _CubeWheelPhysics(parent: buildParent(ancestor));
  }

  @override
  double? get dragStartDistanceMotionThreshold => 2.0;

  @override
  double get minFlingDistance => 3.0;

  @override
  double get minFlingVelocity => 30.0;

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
    double targetPage;
    double launchVelocity = velocity;

    if (absV < tolerance.velocity) {
      targetPage = currentPage.roundToDouble();
    } else if (absV < 850.0) {
      targetPage = velocity > 0 ? currentPage.ceilToDouble() : currentPage.floorToDouble();
    } else if (absV < 2200.0) {
      final pages = ((absV - 850.0) / 140.0 + 2.0).clamp(2.0, 12.0);
      targetPage = (currentPage + (velocity > 0 ? pages : -pages)).roundToDouble();
      launchVelocity = velocity * 1.45;
    } else {
      final extra = math.pow((absV - 2000.0) / 380.0, 1.45).toDouble();
      final pages = (12.0 + extra).clamp(12.0, 65.0);
      targetPage = (currentPage + (velocity > 0 ? pages : -pages)).roundToDouble();
      launchVelocity = velocity * 2.1;
    }

    final targetPixels = (targetPage * pageWidth).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((targetPixels - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      const SpringDescription(mass: 0.55, stiffness: 88.0, damping: 17.5),
      position.pixels,
      targetPixels,
      launchVelocity,
      tolerance: tolerance,
    );
  }
}

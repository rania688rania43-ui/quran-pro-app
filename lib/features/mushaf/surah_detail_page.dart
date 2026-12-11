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
  const SurahDetailPage({super.key, required this.surah, this.initialVerse = 1, this.onToggleTheme});

  @override
  State<SurahDetailPage> createState() => _SurahDetailPageState();
}

class _SurahDetailPageState extends State<SurahDetailPage> {
  late Surah _currentSurah;
  List<Surah> _allSurahs = [];
  List<Verse> _verses = [];
  List<String> _bookmarks = [];
  bool _isLoading = true;
  bool _tajwidEnabled = true;
  bool _showTranslation = true;
  bool _showLatin = false;
  bool _isPageMode = false;
  String _rasmType = 'indopak';
  double _arabicFontSize = 28.0;

  int _lastReadSurahId = 1;
  int _lastReadVerseNum = 1;
  final ValueNotifier<int> _focusedVerseNotifier = ValueNotifier<int>(1);
  int? _blinkVerseNumber;
  bool _blinkOn = false;
  bool _isJumping = false;
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _verseKeys = {};

  @override
  void initState() {
    super.initState();
    _currentSurah = widget.surah;
    _focusedVerseNotifier.value = widget.initialVerse;
    if (!QuranAudioService.instance.isPlayerVisible.value) {
      QuranAudioService.instance.currentSurahId.value = _currentSurah.id;
      QuranAudioService.instance.currentVerse.value = widget.initialVerse;
    }
    _scrollController.addListener(_trackVisibleVerse);
    _loadVerses(_currentSurah, targetVerse: widget.initialVerse);
    QuranAudioService.instance.currentSurahId.addListener(_onAudioSurahChanged);
    QuranAudioService.instance.currentVerse.addListener(_onAudioVerseChanged);
  }

  void _trackVisibleVerse() {
    if (_isJumping || _isPageMode || _verses.isEmpty) return;
    if (_scrollController.hasClients) {
      final pos = _scrollController.position;
      if (pos.maxScrollExtent > 0) {
        final ratio = (pos.pixels / pos.maxScrollExtent).clamp(0.0, 1.0);
        final estIdx = (ratio * (_verses.length - 1)).round().clamp(0, _verses.length - 1);
        final estVerse = _verses[estIdx].verseNumber;
        if (_focusedVerseNotifier.value != estVerse) {
          _focusedVerseNotifier.value = estVerse;
        }
      }
    }
  }

  void _jumpToFocusedVerse() {
    final targetVerse = _focusedVerseNotifier.value;
    _isJumping = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 120));
      if (!mounted) return;
      final ctx = _verseKeys[targetVerse]?.currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 280), alignment: 0.42);
      } else if (_scrollController.hasClients && _verses.isNotEmpty) {
        final ratio = ((targetVerse - 1) / _verses.length).clamp(0.0, 1.0);
        _scrollController.jumpTo(ratio * _scrollController.position.maxScrollExtent);
      }
      _isJumping = false;
      _triggerVerseBlink(targetVerse);
    });
  }
  Future<void> _triggerVerseBlink(int verseNum) async {
    for (int i = 0; i < 6; i++) {
      await Future.delayed(const Duration(milliseconds: 320));
      if (!mounted) return;
      setState(() {
        _blinkVerseNumber = verseNum;
        _blinkOn = i.isEven;
      });
    }
    if (mounted) setState(() { _blinkVerseNumber = null; _blinkOn = false; });
  }

  Future<void> _loadVerses(Surah targetSurah, {int targetVerse = 1}) async {
    setState(() => _isLoading = true);
    if (_allSurahs.isEmpty) _allSurahs = await DatabaseHelper.instance.getAllSurahs();
    final verses = await DatabaseHelper.instance.getVersesBySurah(targetSurah.id);
    final prefs = await SharedPreferences.getInstance();
    _verseKeys.clear();
    for (final v in verses) {
      _verseKeys[v.verseNumber] = GlobalKey();
    }
    if (!mounted) return;
    _focusedVerseNotifier.value = targetVerse;
    setState(() {
      _currentSurah = targetSurah;
      _verses = verses;
      _bookmarks = prefs.getStringList('bookmarks') ?? [];
      _lastReadSurahId = prefs.getInt('last_surah_id') ?? 1;
      _lastReadVerseNum = prefs.getInt('last_verse_number') ?? 1;
      _arabicFontSize = prefs.getDouble('arabic_font_size') ?? 28.0;
      _tajwidEnabled = prefs.getBool('tajwid_enabled') ?? true;
      _showTranslation = prefs.getBool('show_translation') ?? true;
      _showLatin = prefs.getBool('show_latin') ?? false;
      _rasmType = prefs.getString('rasm_type') ?? 'indopak';
      _isLoading = false;
    });
    if (targetVerse > 1) _jumpToFocusedVerse();
  }

  Future<void> _onAudioSurahChanged() async {
    final newSurahId = QuranAudioService.instance.currentSurahId.value;
    if (newSurahId != _currentSurah.id && mounted) {
      final nextSurah = _allSurahs.firstWhere((s) => s.id == newSurahId, orElse: () => _currentSurah);
      await _loadVerses(nextSurah);
    }
  }

  void _onAudioVerseChanged() {
    if (!mounted) return;
    final verseNum = QuranAudioService.instance.currentVerse.value;
    _focusedVerseNotifier.value = verseNum;
    if (QuranAudioService.instance.isPlaying.value && _verseKeys[verseNum]?.currentContext != null) {
      Scrollable.ensureVisible(_verseKeys[verseNum]!.currentContext!, duration: const Duration(milliseconds: 450), alignment: 0.15);
    }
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${AppLang.t('last_read')}: ${_currentSurah.nameLatin} : $verseNumber')));
      }
    }
  }

  Future<void> _toggleBookmark(int verseNumber) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${_currentSurah.id}:$verseNumber';
    final added = !_bookmarks.contains(key);
    setState(() => added ? _bookmarks.add(key) : _bookmarks.remove(key));
    await prefs.setStringList('bookmarks', _bookmarks);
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
                  TabBar(labelColor: const Color(0xFF1E5641), tabs: [Tab(text: AppLang.t('surah').toUpperCase()), Tab(text: AppLang.t('juz').toUpperCase()), Tab(text: AppLang.t('page').toUpperCase())]),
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

  void _showSpeedDialog() {
    const options = [{'label': '0.75x', 'val': 0.75}, {'label': '1.0x', 'val': 1.0}, {'label': '1.25x', 'val': 1.25}, {'label': '1.5x', 'val': 1.5}];
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(AppLang.t('speed')),
        children: options.map((o) => RadioListTile<double>(
          title: Text(o['label'] as String),
          value: o['val'] as double,
          groupValue: QuranAudioService.instance.playbackSpeed.value,
          onChanged: (v) async { if (v != null) await QuranAudioService.instance.setSpeed(v); if (ctx.mounted) Navigator.pop(ctx); setState(() {}); },
        )).toList(),
      ),
    );
  }

  void _showRepeatDialog() {
    const options = [{'label': '1x', 'val': 1}, {'label': '2x', 'val': 2}, {'label': '3x', 'val': 3}, {'label': '5x', 'val': 5}, {'label': '∞', 'val': 0}];
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(AppLang.t('repeat')),
        children: options.map((o) => RadioListTile<int>(
          title: Text(o['label'] as String),
          value: o['val'] as int,
          groupValue: QuranAudioService.instance.repeatTarget.value,
          onChanged: (v) { if (v != null) QuranAudioService.instance.setAyahRepeatCount(v); Navigator.pop(ctx); setState(() {}); },
        )).toList(),
      ),
    );
  }
  void _showStopLimitSheet() {
    int selectedVerse = _currentSurah.totalVerses;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(AppLang.t('limit'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ListTile(leading: const Icon(Icons.all_inclusive), title: const Text('114 (An-Nas)'), onTap: () { QuranAudioService.instance.setStopLimit(null, null); Navigator.pop(context); setState(() {}); }),
              ListTile(leading: const Icon(Icons.flag_outlined), title: Text(_currentSurah.nameLatin), onTap: () { QuranAudioService.instance.setStopLimit(-1, null); Navigator.pop(context); setState(() {}); }),
              Row(children: [
                Text('${AppLang.t('verses')}: '),
                DropdownButton<int>(value: selectedVerse, items: List.generate(_currentSurah.totalVerses, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(), onChanged: (val) { if (val != null) setModalState(() => selectedVerse = val); }),
                const Spacer(),
                ElevatedButton(onPressed: () { QuranAudioService.instance.setStopLimit(_currentSurah.id, selectedVerse); Navigator.pop(context); setState(() {}); }, child: const Text('OK')),
              ]),
            ]),
          ),
        ),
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
          ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('Copy'), onTap: () { Navigator.pop(context); Clipboard.setData(ClipboardData(text: '${verse.textUthmani}\n${verse.translationId} (QS. ${_currentSurah.nameLatin}: ${verse.verseNumber})')); }),
          ListTile(leading: Icon(isBookmarked ? Icons.bookmark_remove : Icons.bookmark_add_outlined), title: Text(AppLang.t('tab_bookmark')), onTap: () { Navigator.pop(context); _toggleBookmark(verse.verseNumber); }),
          ListTile(leading: const Icon(Icons.push_pin_outlined), title: Text(AppLang.t('last_read')), onTap: () { Navigator.pop(context); _saveLastRead(verse.verseNumber, notify: true); }),
        ]),
      ),
    );
  }

  Future<void> _updateArabicFontSize(double newVal, void Function(void Function()) setModalState) async {
    final clamped = newVal.clamp(20.0, 42.0);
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
                  items: const [DropdownMenuItem(value: 'uthmani', child: Text('Utsmani (Madinah)')), DropdownMenuItem(value: 'indopak', child: Text('IndoPak'))],
                  onChanged: (v) async { if (v != null) { setModalState(() => _rasmType = v); setState(() => _rasmType = v); final prefs = await SharedPreferences.getInstance(); await prefs.setString('rasm_type', v); } },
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
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(AppLang.t('tajwid_color'), style: const TextStyle(fontSize: 13.5)), value: _tajwidEnabled, onChanged: (val) async { setModalState(() => _tajwidEnabled = val); setState(() => _tajwidEnabled = val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('tajwid_enabled', val); }),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.color_lens_outlined),
                  title: Text(AppLang.t('tajwid_guide'), style: const TextStyle(fontSize: 13)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const TajwidSettingsPage())).then((_) => setState(() {})); },
                ),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(AppLang.t('show_latin'), style: const TextStyle(fontSize: 13.5)), value: _showLatin, onChanged: (val) async { setModalState(() => _showLatin = val); setState(() => _showLatin = val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('show_latin', val); }),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(AppLang.t('show_translation'), style: const TextStyle(fontSize: 13.5)), value: _showTranslation, onChanged: (val) async { setModalState(() => _showTranslation = val); setState(() => _showTranslation = val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('show_translation', val); }),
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
    QuranAudioService.instance.currentSurahId.removeListener(_onAudioSurahChanged);
    QuranAudioService.instance.currentVerse.removeListener(_onAudioVerseChanged);
    _focusedVerseNotifier.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _goToNextSurah() {
    if (_currentSurah.id >= 114 || _allSurahs.isEmpty) return;
    final nextSurah = _allSurahs.firstWhere((s) => s.id == _currentSurah.id + 1, orElse: () => _currentSurah);
    _loadVerses(nextSurah, targetVerse: 1);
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

  Widget _buildSurahHeader() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showBasmalah = _currentSurah.id != 1 && _currentSurah.id != 9;
    final vocalizedTitle = (_currentSurah.id >= 1 && _currentSurah.id <= 114) ? _vocalizedSurahNames[_currentSurah.id - 1] : _currentSurah.nameArabic;
    final headerBaseSize = _arabicFontSize > 28.0 ? 28.0 : _arabicFontSize;
    final titleColor = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF1E5641);
    final subColor = isDark ? Colors.white70 : const Color(0xFF4A5550);
    final lineColor = isDark ? Colors.white24 : const Color(0xFF1E5641).withOpacity(0.28);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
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
          style: TextStyle(color: titleColor, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(
          '${_currentSurah.revelationPlace.toUpperCase()} • ${_currentSurah.totalVerses} ${AppLang.t('verses').toUpperCase()}',
          textAlign: TextAlign.center,
          style: TextStyle(color: subColor, fontSize: 11.5, letterSpacing: 0.6),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Divider(color: lineColor, thickness: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Transform.rotate(
              angle: 0.785398,
              child: Container(width: 6, height: 6, color: titleColor.withOpacity(0.55)),
            ),
          ),
          Expanded(child: Divider(color: lineColor, thickness: 1)),
        ]),
        if (showBasmalah) ...[
          const SizedBox(height: 14),
          Text(
            'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'LPMQ', fontSize: headerBaseSize + 2, color: titleColor, fontWeight: FontWeight.w400),
          ),
          const SizedBox(height: 4),
        ],
      ]),
    );
  }

  String _verseArabicSource(Verse v) {
    return _rasmType == 'indopak' && v.textIndopak.isNotEmpty ? v.textIndopak : v.textUthmani;
  }

  Widget _buildNextSurahFooter(Color primary) {
    if (_currentSurah.id >= 114 || _allSurahs.isEmpty) return const SizedBox(height: 24);
    final nextSurah = _allSurahs.firstWhere((s) => s.id == _currentSurah.id + 1, orElse: () => _currentSurah);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 36),
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(backgroundColor: primary, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        onPressed: _goToNextSurah,
        icon: const Icon(Icons.arrow_forward_rounded),
        label: Text('${AppLang.t('next_surah_btn')}: ${nextSurah.nameLatin}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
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
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: child,
        ),
      ),
    );
  }

  Widget _buildMushafPageView(Color primary, Color defaultArabicColor, int activeVerse, bool playing) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseStyle = TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor);
    return _buildLeftScrollbar(
      child: ListView.builder(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        padding: const EdgeInsets.only(bottom: 120),
        itemCount: _verses.length + 2,
        itemBuilder: (context, index) {
          if (index == 0) return _buildSurahHeader();
          if (index == _verses.length + 1) return _buildNextSurahFooter(primary);
          final v = _verses[index - 1];
          final isCurrent = (playing && activeVerse == v.verseNumber) || (!playing && _focusedVerseNotifier.value == v.verseNumber);
          final altBg = v.verseNumber.isEven ? (isDark ? Colors.white.withOpacity(0.03) : const Color(0xFFF2ECE0)) : Colors.transparent;
          return InkWell(
            onTap: () { _focusedVerseNotifier.value = v.verseNumber; _showVerseActions(v); },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(color: isCurrent ? primary.withOpacity(0.16) : altBg, border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.22)))),
              child: RichText(
                textAlign: TextAlign.right,
                textDirection: TextDirection.rtl,
                text: TextSpan(children: [
                  ...TajwidHelper.buildTajwidSpans(_verseArabicSource(v), baseStyle, _tajwidEnabled),
                  TextSpan(text: TajwidHelper.endOfVerseSymbol(v.verseNumber), style: baseStyle.copyWith(color: primary, fontSize: _arabicFontSize * 0.9)),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultArabicColor = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF1F1A17);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E5641),
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_currentSurah.nameLatin, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5, color: Colors.white)),
          ValueListenableBuilder<int>(
            valueListenable: _focusedVerseNotifier,
            builder: (_, focusedNum, __) {
              if (_verses.isEmpty) return const SizedBox.shrink();
              final focusedVerseObj = _verses.firstWhere((v) => v.verseNumber == focusedNum, orElse: () => _verses.first);
              return Text('${AppLang.t('page')} ${focusedVerseObj.page} • ${AppLang.t('juz')} ${focusedVerseObj.juz}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.white70));
            },
          ),
        ]),
        actions: [
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.alt_route_rounded), onPressed: _showJumpToDialog),
          IconButton(visualDensity: VisualDensity.compact, icon: Icon(_isPageMode ? Icons.view_agenda_outlined : Icons.auto_stories_outlined), onPressed: () { final backToBaris = _isPageMode; setState(() => _isPageMode = !_isPageMode); if (backToBaris) _jumpToFocusedVerse(); }),
          if (widget.onToggleTheme != null) IconButton(visualDensity: VisualDensity.compact, icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined), onPressed: widget.onToggleTheme),
          IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.settings_outlined), onPressed: _showReadingSettings),
        ],
      ),
      body: NotificationListener<OverscrollNotification>(
        onNotification: (notif) {
          if (notif.overscroll > 45 && notif.metrics.pixels >= notif.metrics.maxScrollExtent - 10) _goToNextSurah();
          return false;
        },
        child: ValueListenableBuilder<bool>(
          valueListenable: QuranAudioService.instance.isPlaying,
          builder: (_, playing, __) {
            final activeVerse = QuranAudioService.instance.currentVerse.value;
            if (_isLoading) return const Center(child: CircularProgressIndicator());
            if (_isPageMode) return _buildMushafPageView(primary, defaultArabicColor, activeVerse, playing);
            final baseStyle = TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 2.15, fontWeight: FontWeight.w500, color: defaultArabicColor);

            return _buildLeftScrollbar(
              child: ListView.builder(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                cacheExtent: 900,
                padding: const EdgeInsets.only(bottom: 120),
                itemCount: _verses.length + 2,
                itemBuilder: (context, index) {
                  if (index == 0) return _buildSurahHeader();
                  if (index == _verses.length + 1) return _buildNextSurahFooter(primary);

                  final verse = _verses[index - 1];
                  final isThisVerseActive = QuranAudioService.instance.isPlayerVisible.value && QuranAudioService.instance.currentSurahId.value == _currentSurah.id && activeVerse == verse.verseNumber;
                  final isThisVersePlaying = isThisVerseActive && playing;
                  final isBookmarked = _bookmarks.contains('${_currentSurah.id}:${verse.verseNumber}');
                  final isLastRead = _lastReadSurahId == _currentSurah.id && _lastReadVerseNum == verse.verseNumber;
                  final isBlinking = _blinkVerseNumber == verse.verseNumber && _blinkOn;
                  final altBg = verse.verseNumber.isEven ? (isDark ? Colors.white.withOpacity(0.03) : const Color(0xFFF2ECE0)) : Colors.transparent;
                  final rowBg = isBlinking ? primary.withOpacity(0.25) : (isThisVerseActive ? primary.withOpacity(0.16) : altBg);

                  return InkWell(
                    key: _verseKeys[verse.verseNumber],
                    onTap: () { _focusedVerseNotifier.value = verse.verseNumber; _showVerseActions(verse); },
                    onLongPress: () { _focusedVerseNotifier.value = verse.verseNumber; _showVerseActions(verse); },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                      decoration: BoxDecoration(color: rowBg, border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.18)))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Row(children: [
                          CircleAvatar(radius: 15, backgroundColor: isThisVerseActive ? primary : primary.withOpacity(0.12), child: Text('${verse.verseNumber}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isThisVerseActive ? Colors.white : primary))),
                          const SizedBox(width: 4),
                          IconButton(icon: Icon(isThisVersePlaying ? Icons.pause_circle_filled_rounded : Icons.play_circle_outline_rounded, color: primary, size: 28), onPressed: () { if (isThisVerseActive) { QuranAudioService.instance.togglePlayPause(); } else { QuranAudioService.instance.playSurahFromVerse(_currentSurah.id, verse.verseNumber); } }),
                          const Spacer(),
                          if (isLastRead) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(Icons.push_pin_rounded, color: primary, size: 20)),
                          if (isBookmarked) IconButton(icon: const Icon(Icons.bookmark, color: Colors.orange), onPressed: () => _toggleBookmark(verse.verseNumber)),
                        ]),
                        const SizedBox(height: 8),
                        RichText(textAlign: TextAlign.right, textDirection: TextDirection.rtl, text: TextSpan(children: [...TajwidHelper.buildTajwidSpans(_verseArabicSource(verse), baseStyle, _tajwidEnabled), TextSpan(text: TajwidHelper.endOfVerseSymbol(verse.verseNumber), style: baseStyle.copyWith(color: primary, fontSize: _arabicFontSize * 0.92))])),
                        if (_showLatin && verse.transliteration.isNotEmpty) ...[const SizedBox(height: 10), Text(TajwidHelper.toLatin(verse.transliteration), style: TextStyle(fontSize: 14, color: primary, height: 1.45))],
                        if (_showTranslation) ...[const SizedBox(height: 10), Text(_cleanTranslation(verse.translationId), style: const TextStyle(fontSize: 15.5, height: 1.55))],
                      ]),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: QuranAudioService.instance.isPlayerVisible,
        builder: (_, visible, __) {
          if (!visible) return const SizedBox.shrink();
          final playingSurahId = QuranAudioService.instance.currentSurahId.value;
          final playingSurahObj = _allSurahs.firstWhere((s) => s.id == playingSurahId, orElse: () => _currentSurah);
          final isDifferentSurah = playingSurahId != _currentSurah.id;
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, -2))]),
            child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
              ValueListenableBuilder<String?>(
                valueListenable: QuranAudioService.instance.downloadStatus,
                builder: (_, dl, __) => dl == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 4), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: primary)), const SizedBox(width: 6), Text(dl, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primary))])),
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(child: ValueListenableBuilder<int>(valueListenable: QuranAudioService.instance.currentVerse, builder: (_, vNum, __) => Text('QS. ${playingSurahObj.nameLatin} : $vNum • ${QuranAudioService.instance.selectedReciter.value.name}', overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12)))),
                if (isDifferentSurah) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => _loadVerses(playingSurahObj, targetVerse: QuranAudioService.instance.currentVerse.value),
                    child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(8)), child: const Text('➔', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold))),
                  ),
                ],
              ]),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                ValueListenableBuilder<double>(valueListenable: QuranAudioService.instance.playbackSpeed, builder: (_, speed, __) => InkWell(onTap: _showSpeedDialog, child: Column(children: [Text(AppLang.t('speed'), style: const TextStyle(fontSize: 9, color: Colors.grey)), Text('${speed}x', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12))]))),
                ValueListenableBuilder<int>(valueListenable: QuranAudioService.instance.repeatTarget, builder: (_, target, __) => InkWell(onTap: _showRepeatDialog, child: Column(children: [Text(AppLang.t('repeat'), style: const TextStyle(fontSize: 9, color: Colors.grey)), Text(target == 0 ? '∞' : '${target}x', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12))]))),
                IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: QuranAudioService.instance.skipToPrevious),
                ValueListenableBuilder<bool>(valueListenable: QuranAudioService.instance.isPlaying, builder: (_, playing, __) => IconButton(iconSize: 36, icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded, color: primary), onPressed: QuranAudioService.instance.togglePlayPause)),
                IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: QuranAudioService.instance.skipToNext),
                IconButton(icon: const Icon(Icons.stop_rounded), onPressed: QuranAudioService.instance.stop),
                ValueListenableBuilder<int?>(valueListenable: QuranAudioService.instance.stopTargetSurah, builder: (_, limitSurah, __) => InkWell(onTap: _showStopLimitSheet, child: Column(children: [Text(AppLang.t('limit'), style: const TextStyle(fontSize: 9, color: Colors.grey)), Text(limitSurah == null ? '114' : (limitSurah == -1 ? '1' : '${QuranAudioService.instance.stopTargetVerse.value}'), style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 11))]))),
              ]),
            ])),
          );
        },
      ),
    );
  }
}

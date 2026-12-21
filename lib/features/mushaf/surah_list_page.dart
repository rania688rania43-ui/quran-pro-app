import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/localization/app_lang.dart';
import '../../core/theme/quran_theme.dart';
import '../../core/models/quran_models.dart';
import '../audio_player/audio_service.dart';
import '../doa/doa_dzikir_page.dart';
import '../info/app_info_page.dart';
import '../playlist/playlist_page.dart';
import '../prayer/prayer_qibla_page.dart';
import '../search/search_page.dart';
import 'surah_detail_page.dart';

class SurahListPage extends StatefulWidget {
  final VoidCallback onToggleTheme;
  const SurahListPage({super.key, required this.onToggleTheme});

  @override
  State<SurahListPage> createState() => _SurahListPageState();
}

class _SurahListPageState extends State<SurahListPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _bottomNavIndex = 0;

  List<Surah> _surahs = [];
  List<String> _bookmarks = [];
  Set<String> _selectedBookmarks = {};
  bool _isBookmarkSelectMode = false;
  Set<int> _downloadedSurahs = {};
  bool _isLoading = true;
  bool _showSurahFilter = false;
  String _surahQuery = '';
  final TextEditingController _filterCtrl = TextEditingController();

  int _lastSurahId = 1;
  String _lastSurahName = 'Al-Fatihah';
  int _lastVerseNumber = 1;

  static const Color _darkGreen = Color(0xFF1E5641);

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

  static const List<Map<String, dynamic>> _juzList = [
    {'juz': 1, 'surahId': 1, 'surahName': 'Al-Fatihah', 'ayah': 1},
    {'juz': 2, 'surahId': 2, 'surahName': 'Al-Baqarah', 'ayah': 142},
    {'juz': 3, 'surahId': 2, 'surahName': 'Al-Baqarah', 'ayah': 253},
    {'juz': 4, 'surahId': 3, 'surahName': 'Ali \'Imran', 'ayah': 93},
    {'juz': 5, 'surahId': 4, 'surahName': 'An-Nisa\'', 'ayah': 24},
    {'juz': 6, 'surahId': 4, 'surahName': 'An-Nisa\'', 'ayah': 148},
    {'juz': 7, 'surahId': 5, 'surahName': 'Al-Ma\'idah', 'ayah': 82},
    {'juz': 8, 'surahId': 6, 'surahName': 'Al-An\'am', 'ayah': 111},
    {'juz': 9, 'surahId': 7, 'surahName': 'Al-A\'raf', 'ayah': 88},
    {'juz': 10, 'surahId': 8, 'surahName': 'Al-Anfal', 'ayah': 41},
    {'juz': 11, 'surahId': 9, 'surahName': 'At-Taubah', 'ayah': 93},
    {'juz': 12, 'surahId': 11, 'surahName': 'Hud', 'ayah': 6},
    {'juz': 13, 'surahId': 12, 'surahName': 'Yusuf', 'ayah': 53},
    {'juz': 14, 'surahId': 15, 'surahName': 'Al-Hijr', 'ayah': 1},
    {'juz': 15, 'surahId': 17, 'surahName': 'Al-Isra\'', 'ayah': 1},
    {'juz': 16, 'surahId': 18, 'surahName': 'Al-Kahf', 'ayah': 75},
    {'juz': 17, 'surahId': 21, 'surahName': 'Al-Anbiya\'', 'ayah': 1},
    {'juz': 18, 'surahId': 23, 'surahName': 'Al-Mu\'minun', 'ayah': 1},
    {'juz': 19, 'surahId': 25, 'surahName': 'Al-Furqan', 'ayah': 21},
    {'juz': 20, 'surahId': 27, 'surahName': 'An-Naml', 'ayah': 56},
    {'juz': 21, 'surahId': 29, 'surahName': 'Al-\'Ankabut', 'ayah': 46},
    {'juz': 22, 'surahId': 33, 'surahName': 'Al-Ahzab', 'ayah': 31},
    {'juz': 23, 'surahId': 36, 'surahName': 'Yasin', 'ayah': 28},
    {'juz': 24, 'surahId': 39, 'surahName': 'Az-Zumar', 'ayah': 32},
    {'juz': 25, 'surahId': 41, 'surahName': 'Fussilat', 'ayah': 47},
    {'juz': 26, 'surahId': 46, 'surahName': 'Al-Ahqaf', 'ayah': 1},
    {'juz': 27, 'surahId': 51, 'surahName': 'Az-Zariyat', 'ayah': 31},
    {'juz': 28, 'surahId': 58, 'surahName': 'Al-Mujadalah', 'ayah': 1},
    {'juz': 29, 'surahId': 67, 'surahName': 'Al-Mulk', 'ayah': 1},
    {'juz': 30, 'surahId': 78, 'surahName': 'An-Naba\'', 'ayah': 1},
  ];
  static const MethodChannel _widgetNavCh = MethodChannel('com.quranpro.app/adhan');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadInitialData();
    _checkWidgetTabRoute();
  }

  Future<void> _checkWidgetTabRoute() async {
    try {
      final idx = await _widgetNavCh.invokeMethod<int>('consumeWidgetTab');
      if (idx != null && idx >= 0 && idx <= 3 && mounted) {
        setState(() {
          _bottomNavIndex = idx;
          if (idx == 1) _tabController.index = 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadInitialData() async {
    final surahs = await DatabaseHelper.instance.getAllSurahs();
    final prefs = await SharedPreferences.getInstance();
    await QuranAudioService.instance.refreshDownloadedSurahs();
    final downloaded = QuranAudioService.instance.downloadedSurahIds.value;
    if (!mounted) return;
    setState(() {
      _surahs = surahs;
      _downloadedSurahs = downloaded;
      _lastSurahId = prefs.getInt('last_surah_id') ?? 1;
      _lastSurahName = prefs.getString('last_surah_name') ?? 'Al-Fatihah';
      _lastVerseNumber = prefs.getInt('last_verse_number') ?? 1;
      _bookmarks = prefs.getStringList('bookmarks') ?? [];
      _selectedBookmarks.removeWhere((k) => !_bookmarks.contains(k));
      if (_bookmarks.isEmpty) _isBookmarkSelectMode = false;
      _isLoading = false;
    });
  }

  Future<void> _confirmDeleteSelectedBookmarks() async {
    if (_selectedBookmarks.isEmpty) return;
    final count = _selectedBookmarks.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus Bookmark', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('Apakah Anda yakin ingin menghapus $count bookmark yang ditandai?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLang.t('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade700, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _bookmarks.removeWhere((item) => _selectedBookmarks.contains(item));
        _selectedBookmarks.clear();
        _isBookmarkSelectMode = false;
      });
      await prefs.setStringList('bookmarks', _bookmarks);
    }
  }

  void _showLanguageDialog() {
    final activeCode = AppLang.currentCode.value;
    final activeList = AppLang.supportedLanguages.where((e) => e['code'] == activeCode).toList();
    final othersList = AppLang.supportedLanguages.where((e) => e['code'] != activeCode).toList()
      ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
    final orderedLangs = [...activeList, ...othersList];

    showDialog(
      context: context,
      builder: (ctx) => _LanguagePickerDialog(
        orderedLangs: orderedLangs,
        activeCode: activeCode,
        onSelect: (code) async {
          Navigator.pop(ctx);
          if (!mounted) return;
          final langObj = AppLang.supportedLanguages.firstWhere((e) => e['code'] == code, orElse: () => {'native': code.toUpperCase()});
          String statusMsg = langObj['native'] as String;
          StateSetter? setProgressState;
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (_) => StatefulBuilder(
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
            if (mounted) Navigator.of(context, rootNavigator: true).pop();
          }
          if (mounted) setState(() {});
        },
      ),
    );
  }
  Future<void> _openLastRead() async {
    final prefs = await SharedPreferences.getInstance();
    final sId = prefs.getInt('last_surah_id') ?? _lastSurahId;
    final sName = prefs.getString('last_surah_name') ?? _lastSurahName;
    final vNum = prefs.getInt('last_verse_number') ?? _lastVerseNumber;
    await _openSurahById(sId, sName, verseNumber: vNum);
  }

  Future<void> _openSurahById(int surahId, String fallbackName, {int verseNumber = 1}) async {
    final target = _surahs.firstWhere(
      (s) => s.id == surahId,
      orElse: () => Surah(id: surahId, nameArabic: '', nameLatin: fallbackName, translationId: '', revelationPlace: 'Mekah', totalVerses: 7),
    );
    await Navigator.push(context, MaterialPageRoute(builder: (_) => SurahDetailPage(surah: target, initialVerse: verseNumber, onToggleTheme: widget.onToggleTheme)));
    await _loadInitialData();
  }

  Future<void> _startDownloadSurah(Surah surah) async {
    int done = 0;
    int total = surah.totalVerses;
    late StateSetter updateDialog;
    bool closed = false;
    final reciterName = QuranAudioService.instance.selectedReciter.value.name;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          updateDialog = setDialogState;
          final pct = total > 0 ? ((done / total) * 100).round() : 0;
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$reciterName\nQS. ${surah.nameLatin} ($done/$total)', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              LinearProgressIndicator(value: total > 0 ? done / total : 0),
              const SizedBox(height: 8),
              Text('$pct%', style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
            actions: [TextButton(onPressed: () { closed = true; Navigator.pop(ctx); }, child: Text(AppLang.t('close')))],
          );
        },
      ),
    );

    await QuranAudioService.instance.downloadSurah(surah.id, (d, t) {
      done = d;
      total = t;
      if (!closed) updateDialog(() {});
    });

    if (mounted) {
      setState(() => _downloadedSurahs.add(surah.id));
      if (!closed) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QS. ${surah.nameLatin} (Offline OK)')));
      }
    }
  }

  Future<void> _confirmExitApp() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLang.t('exit_title')),
        content: Text(AppLang.t('exit_body')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLang.t('cancel'))),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppLang.t('exit_btn'))),
        ],
      ),
    );
    if (shouldExit == true) SystemNavigator.pop();
  }
  String _normQuery(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  bool _matchesSmartSurah(Surah s, String rawQuery) {
    final q = rawQuery.trim();
    if (q.isEmpty) return true;
    if ('${s.id}' == q) return true;
    final nq = _normQuery(q);
    if (nq.isEmpty) return true;
    final nameNorm = _normQuery(s.nameLatin);
    final transNorm = _normQuery(s.translationId);
    return nameNorm.contains(nq) || transNorm.contains(nq);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _checkWidgetTabRoute();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  void _showColorThemeDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final code = AppLang.currentCode.value;
    if (isDark) {
      final infoTitle = (code == 'id' || code == 'ms') ? 'Mode Malam Aktif' : 'Dark Mode Active';
      final infoBody = (code == 'id' || code == 'ms')
          ? 'Mode Malam hanya menggunakan 1 tema gelap (Hitam, Abu-abu & Putih Terang) agar nyaman di mata. Nonaktifkan Mode Malam untuk memilih warna tema lainnya.'
          : 'Dark Mode uses a single dark monochrome theme for eye comfort. Turn off Dark Mode to choose other theme colors.';
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(children: [
            const Icon(Icons.dark_mode_rounded, color: Colors.white, size: 21),
            const SizedBox(width: 8),
            Expanded(child: Text(infoTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          ]),
          content: Text(infoBody, style: const TextStyle(fontSize: 13.5, height: 1.45)),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('close')))],
        ),
      );
      return;
    }
    final title = (code == 'id' || code == 'ms') ? 'Pilih Warna Tema' : 'Select Theme Color';
    showDialog(
      context: context,
      builder: (ctx) => ValueListenableBuilder<Color>(
        valueListenable: QuranTheme.primaryNotifier,
        builder: (_, activeColor, __) {
          final items = <Widget>[
            ...QuranTheme.paletteOptions.map((item) {
              final c = item['color'] as Color;
              final name = item['name'] as String;
              final isSelected = c.value == activeColor.value;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () async {
                  await QuranTheme.setPrimaryColor(c);
                  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
                    systemNavigationBarColor: QuranTheme.darkerFrame(c),
                    systemNavigationBarIconBrightness: Brightness.light,
                  ));
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? Colors.amberAccent : Colors.black12,
                          width: isSelected ? 3 : 1.5,
                        ),
                      ),
                      child: isSelected ? const Icon(Icons.check_rounded, color: Colors.white, size: 22) : null,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10.5, fontWeight: isSelected ? FontWeight.bold : FontWeight.w500),
                    ),
                  ],
                ),
              );
            }),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                await QuranTheme.resetPrimaryColor();
                SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
                  systemNavigationBarColor: QuranTheme.darkerFrame(QuranTheme.defaultBrandColor),
                  systemNavigationBarIconBrightness: Brightness.light,
                ));
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.grey.withOpacity(0.14),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.grey.withOpacity(0.45), width: 1.5),
                    ),
                    child: Icon(Icons.refresh_rounded, color: activeColor, size: 21),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Reset',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ];

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(children: [
              Icon(Icons.palette_outlined, color: activeColor, size: 21),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            ]),
            content: SizedBox(
              width: 260,
              child: GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 10,
                childAspectRatio: 0.92,
                children: items,
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('close'))),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLastReadBanner(Color brand, bool isDark) {
    final bannerBg = isDark ? const Color(0xFF1C1C1C) : brand;
    final btnTextCol = isDark ? const Color(0xFF111111) : brand;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _openLastRead,
        child: Container(
          width: double.infinity,
          height: 122,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
          decoration: BoxDecoration(
            color: bannerBg,
            borderRadius: BorderRadius.circular(16),
            border: isDark ? Border.all(color: Colors.white12, width: 1) : null,
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(AppLang.t('last_read'), style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                  const SizedBox(height: 3),
                  Text(
                    'QS. $_lastSurahName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${AppLang.t('verses')} $_lastVerseNumber',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Text(AppLang.t('continue_read'), style: TextStyle(color: btnTextCol, fontSize: 11.5, fontWeight: FontWeight.bold)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buildSecondaryTabBody() {
    if (_bottomNavIndex == 0) {
      return const PrayerQiblaPage(embedded: true);
    }
    if (_bottomNavIndex == 2) {
      return const PlaylistPage(embedded: true);
    }
    return const DoaDzikirPage(embedded: true);
  }
  Widget _buildBookmarkTab(Color primary, bool isDark) {
    final activeAccent = isDark ? Colors.white : primary;
    if (_bookmarks.isEmpty) {
      return Center(
        child: Icon(Icons.bookmark_border_rounded, size: 40, color: primary.withOpacity(0.28)),
      );
    }
    final allSelected = _selectedBookmarks.length == _bookmarks.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
          child: Row(
            children: [
              if (_isBookmarkSelectMode) ...[
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      if (allSelected) {
                        _selectedBookmarks.clear();
                      } else {
                        _selectedBookmarks = Set<String>.from(_bookmarks);
                      }
                    });
                  },
                  icon: Icon(allSelected ? Icons.deselect : Icons.select_all_rounded, size: 18, color: activeAccent),
                  label: Text(allSelected ? 'Batal Semua' : 'Pilih Semua', style: TextStyle(fontSize: 12, color: activeAccent, fontWeight: FontWeight.bold)),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => setState(() {
                    _isBookmarkSelectMode = false;
                    _selectedBookmarks.clear();
                  }),
                  child: Text(AppLang.t('cancel'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ),
                const SizedBox(width: 4),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  onPressed: _selectedBookmarks.isEmpty ? null : _confirmDeleteSelectedBookmarks,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text('Hapus (${_selectedBookmarks.length})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ] else ...[
                Text('${_bookmarks.length} ${AppLang.t('tab_bookmark')}', style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600)),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() {
                    _isBookmarkSelectMode = true;
                    _selectedBookmarks.clear();
                  }),
                  icon: Icon(Icons.checklist_rounded, size: 18, color: activeAccent),
                  label: Text('Tandai', style: TextStyle(fontSize: 12, color: activeAccent, fontWeight: FontWeight.bold)),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            key: const PageStorageKey<String>('bookmark_list_scroll'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            itemCount: _bookmarks.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final keyStr = _bookmarks[index];
              final parts = keyStr.split(':');
              final sId = int.tryParse(parts[0]) ?? 1;
              final vNum = int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1;
              final surahObj = _surahs.firstWhere((s) => s.id == sId, orElse: () => Surah(id: sId, nameArabic: '', nameLatin: 'Surah $sId', translationId: '', revelationPlace: '', totalVerses: 7));
              final isChecked = _selectedBookmarks.contains(keyStr);

              return ListTile(
                leading: _isBookmarkSelectMode
                    ? Checkbox(
                        activeColor: primary,
                        value: isChecked,
                        onChanged: (v) {
                          setState(() {
                            if (v == true) {
                              _selectedBookmarks.add(keyStr);
                            } else {
                              _selectedBookmarks.remove(keyStr);
                            }
                          });
                        },
                      )
                    : Icon(Icons.bookmark, color: activeAccent),
                title: Text('${surahObj.nameLatin} • ${AppLang.t('verses')} $vNum', style: const TextStyle(fontWeight: FontWeight.bold)),
                onLongPress: () {
                  setState(() {
                    _isBookmarkSelectMode = true;
                    _selectedBookmarks.add(keyStr);
                  });
                },
                onTap: () {
                  if (_isBookmarkSelectMode) {
                    setState(() {
                      if (isChecked) {
                        _selectedBookmarks.remove(keyStr);
                      } else {
                        _selectedBookmarks.add(keyStr);
                      }
                    });
                  } else {
                    _openSurahById(sId, surahObj.nameLatin, verseNumber: vNum);
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = isDark ? const Color(0xFFEAEAEA) : Theme.of(context).primaryColor;
    final frameColor = isDark ? const Color(0xFF141414) : QuranTheme.darkerFrame(primary);
    final filteredSurahs = _surahQuery.isEmpty
        ? _surahs
        : _surahs.where((s) => _matchesSmartSurah(s, _surahQuery)).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isBookmarkSelectMode) {
          setState(() { _isBookmarkSelectMode = false; _selectedBookmarks.clear(); });
        } else if (_showSurahFilter) {
          setState(() { _showSurahFilter = false; _filterCtrl.clear(); _surahQuery = ''; });
        } else if (_bottomNavIndex == 1 && _tabController.index != 0) {
          _tabController.animateTo(0);
        } else if (_bottomNavIndex != 0) {
          setState(() {
            _bottomNavIndex = 0;
            _tabController.index = 0;
          });
        } else {
          _confirmExitApp();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 50,
          backgroundColor: frameColor,
          foregroundColor: Colors.white,
          elevation: 0,
          title: Row(
            children: [
              Flexible(
                child: Text(
                  AppLang.t('app_title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.search_rounded, size: 20, color: Colors.white),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchPage())),
              ),
            ],
          ),
          actions: [
            InkWell(
              onTap: _showLanguageDialog,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.language_rounded, size: 15, color: Colors.white),
                  const SizedBox(width: 4),
                  Text(AppLang.currentCode.value.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white)),
                ]),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.palette_outlined, size: 20),
              onPressed: _showColorThemeDialog,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Theme.of(context).brightness == Brightness.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 20,
                color: _bottomNavIndex == 0 ? Colors.white30 : Colors.white,
              ),
              onPressed: _bottomNavIndex == 0 ? null : widget.onToggleTheme,
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.info_outline_rounded, size: 20),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AppInfoPage())),
            ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : Column(children: [
                ValueListenableBuilder<String?>(
                  valueListenable: QuranAudioService.instance.downloadStatus,
                  builder: (_, status, __) => status == null
                      ? const SizedBox.shrink()
                      : Container(
                          width: double.infinity,
                          color: primary.withOpacity(0.12),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          child: Row(children: [
                            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: primary)),
                            const SizedBox(width: 10),
                            Expanded(child: Text(status, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: primary))),
                          ]),
                        ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: QuranAudioService.instance.isPlayerVisible,
                  builder: (_, visible, __) {
                    if (!visible || _bottomNavIndex == 2) return const SizedBox.shrink();
                    final activeSId = QuranAudioService.instance.currentSurahId.value;
                    final activePlTitle = QuranAudioService.instance.activePlaylistTitle.value;
                    final sObj = _surahs.firstWhere((s) => s.id == activeSId, orElse: () => Surah(id: activeSId, nameArabic: '', nameLatin: 'Surah $activeSId', translationId: '', revelationPlace: '', totalVerses: 7));
                    return Container(
                      width: double.infinity,
                      color: primary,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Row(children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              if (activePlTitle != null && activePlTitle.isNotEmpty) {
                                setState(() => _bottomNavIndex = 2);
                              } else {
                                _openSurahById(activeSId, sObj.nameLatin, verseNumber: QuranAudioService.instance.currentVerse.value);
                              }
                            },
                            child: Row(children: [
                              Icon(activePlTitle != null ? Icons.queue_music_rounded : Icons.volume_up_rounded, color: Colors.white, size: 17),
                              const SizedBox(width: 8),
                              Expanded(
                                child: ValueListenableBuilder<int>(
                                  valueListenable: QuranAudioService.instance.currentVerse,
                                  builder: (_, vNum, __) => Text(
                                    activePlTitle != null && activePlTitle.isNotEmpty
                                        ? '$activePlTitle • ${sObj.nameLatin} ($vNum)'
                                        : 'QS. ${sObj.nameLatin} • ${AppLang.t('verses')} $vNum',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ]),
                          ),
                        ),
                        ValueListenableBuilder<bool>(
                          valueListenable: QuranAudioService.instance.isPlaying,
                          builder: (_, playing, __) => InkWell(
                            onTap: QuranAudioService.instance.togglePlayPause,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 21),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: QuranAudioService.instance.stop,
                          child: const Padding(
                            padding: EdgeInsets.only(left: 4, top: 2, bottom: 2),
                            child: Icon(Icons.close_rounded, color: Colors.white70, size: 19),
                          ),
                        ),
                      ]),
                    );
                  },
                ),
            if (!_showSurahFilter && _bottomNavIndex == 1) _buildLastReadBanner(primary, isDark),
            if (_bottomNavIndex == 1) ...[
                  SizedBox(
                    height: 36,
                    child: TabBar(
                      controller: _tabController,
                      indicatorColor: Theme.of(context).brightness == Brightness.dark ? Colors.white : primary,
                      indicatorWeight: 2.5,
                      labelColor: Theme.of(context).brightness == Brightness.dark ? Colors.white : primary,
                      unselectedLabelColor: Colors.grey,
                      labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      onTap: (idx) {
                        if (idx == 0 && _tabController.indexIsChanging == false) {
                          setState(() => _showSurahFilter = !_showSurahFilter);
                        }
                      },
                      tabs: [
                        Tab(text: AppLang.t('surah')),
                        Tab(text: AppLang.t('juz')),
                        Tab(text: AppLang.t('tab_bookmark')),
                      ],
                    ),
                  ),
                  if (_showSurahFilter)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _filterCtrl,
                            autofocus: true,
                            decoration: InputDecoration(
                              hintText: AppLang.t('search_hint'),
                              prefixIcon: const Icon(Icons.search, size: 18),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => setState(() {
                                  _showSurahFilter = false;
                                  _filterCtrl.clear();
                                  _surahQuery = '';
                                }),
                              ),
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (v) => setState(() => _surahQuery = v),
                          ),
                        ),
                      ]),
                    ),
                  Expanded(
                    child: TabBarView(controller: _tabController, children: [
                      ListView.separated(
                        key: const PageStorageKey<String>('surah_list_scroll'),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        itemCount: filteredSurahs.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final surah = filteredSurahs[index];
                          final vocalizedName = (surah.id >= 1 && surah.id <= 114) ? _vocalizedSurahNames[surah.id - 1] : surah.nameArabic;
                          return ValueListenableBuilder<Set<int>>(
                            valueListenable: QuranAudioService.instance.downloadedSurahIds,
                            builder: (_, doneSet, __) {
                              final isDone = doneSet.contains(surah.id) || _downloadedSurahs.contains(surah.id);
                              return ValueListenableBuilder<int?>(
                                valueListenable: QuranAudioService.instance.downloadingSurahId,
                                builder: (_, activeDlId, __) {
                                  final isDownloading = activeDlId == surah.id;
                                  return ListTile(
                                    contentPadding: const EdgeInsets.only(left: 12, right: 6),
                                    leading: CircleAvatar(
                                      radius: 17,
                                      backgroundColor: isDark ? const Color(0xFF242424) : primary.withOpacity(0.1),
                                      child: Text('${surah.id}', style: TextStyle(color: isDark ? const Color(0xFFF2F2F2) : primary, fontWeight: FontWeight.bold, fontSize: 12)),
                                    ),
                                    title: Text(surah.nameLatin, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                    subtitle: Text('${surah.revelationPlace.toUpperCase()} • ${surah.totalVerses} ${AppLang.t('verses').toUpperCase()}', style: const TextStyle(fontSize: 11)),
                                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                      Text(vocalizedName, style: TextStyle(fontFamily: 'LPMQ', fontSize: 20, fontWeight: FontWeight.w500, color: isDark ? const Color(0xFFF2EFE9) : primary)),
                                      const SizedBox(width: 8),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () => _startDownloadSurah(surah),
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: isDownloading
                                              ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: primary))
                                              : Icon(isDone ? Icons.check_circle_rounded : Icons.download_for_offline_outlined, size: 21, color: isDone ? Colors.greenAccent.shade400 : Colors.grey[500]),
                                        ),
                                      ),
                                    ]),
                                    onTap: () => _openSurahById(surah.id, surah.nameLatin),
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                      ListView.separated(
                        key: const PageStorageKey<String>('juz_list_scroll'),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: _juzList.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = _juzList[index];
                          return ListTile(
                            leading: CircleAvatar(backgroundColor: primary.withOpacity(0.1), child: Text('${item['juz']}', style: TextStyle(color: primary, fontWeight: FontWeight.bold))),
                            title: Text('${AppLang.t('juz')} ${item['juz']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('${item['surahName']} • ${AppLang.t('verses')} ${item['ayah']}'),
                            onTap: () => _openSurahById(item['surahId'], item['surahName'], verseNumber: item['ayah']),
                          );
                        },
                      ),
                      _buildBookmarkTab(primary, Theme.of(context).brightness == Brightness.dark),
                    ]),
                  ),
                ] else
                  Expanded(child: _buildSecondaryTabBody()),
              ]),
        bottomNavigationBar: Container(
          color: frameColor,
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 60,
              child: Row(
                children: [
                  _BottomMenuTile(
                    icon: Icons.mosque_rounded,
                    label: AppLang.t('tab_prayer'),
                    isActive: _bottomNavIndex == 0,
                    onTap: () => setState(() => _bottomNavIndex = 0),
                  ),
                  _BottomMenuTile(
                    icon: Icons.menu_book_rounded,
                    label: AppLang.t('tab_quran'),
                    isActive: _bottomNavIndex == 1,
                    onTap: () {
                      if (_bottomNavIndex != 1) {
                        setState(() {
                          _bottomNavIndex = 1;
                          _tabController.index = 0;
                        });
                      }
                    },
                  ),
                  _BottomMenuTile(
                    icon: Icons.headphones_rounded,
                    label: AppLang.t('tab_playlist'),
                    isActive: _bottomNavIndex == 2,
                    onTap: () => setState(() => _bottomNavIndex = 2),
                  ),
                  _BottomMenuTile(
                    icon: Icons.explore_rounded,
                    label: AppLang.t('tab_qibla'),
                    isActive: _bottomNavIndex == 3,
                    onTap: () => setState(() => _bottomNavIndex = 3),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
class _LanguagePickerDialog extends StatefulWidget {
  final List<Map<String, dynamic>> orderedLangs;
  final String activeCode;
  final void Function(String code) onSelect;

  const _LanguagePickerDialog({
    required this.orderedLangs,
    required this.activeCode,
    required this.onSelect,
  });

  @override
  State<_LanguagePickerDialog> createState() => _LanguagePickerDialogState();
}

class _LanguagePickerDialogState extends State<_LanguagePickerDialog> with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 850))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const darkGreen = Color(0xFF1E5641);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(children: [
        const Icon(Icons.language_rounded, color: darkGreen, size: 22),
        const SizedBox(width: 8),
        Expanded(child: Text(AppLang.t('app_language'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
      ]),
      content: SizedBox(
        width: 310,
        height: 360,
        child: AnimatedBuilder(
          animation: _pulseCtrl,
          builder: (_, __) {
            final alpha = 0.08 + (_pulseCtrl.value * 0.16);
            return ListView.builder(
              itemCount: widget.orderedLangs.length,
              itemBuilder: (_, idx) {
                final lang = widget.orderedLangs[idx];
                final code = lang['code'] as String;
                final isSel = code == widget.activeCode;
                return Container(
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: isSel ? darkGreen.withOpacity(alpha) : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: isSel ? Border.all(color: darkGreen.withOpacity(0.35 + _pulseCtrl.value * 0.45), width: 1.2) : null,
                  ),
                  child: ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    leading: CircleAvatar(
                      radius: 14,
                      backgroundColor: isSel ? darkGreen : Colors.grey.withOpacity(0.15),
                      child: Text(code.toUpperCase(), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: isSel ? Colors.white : Colors.grey[700])),
                    ),
                    title: Text(lang['native'] as String, style: TextStyle(fontWeight: isSel ? FontWeight.bold : FontWeight.w500, color: isSel ? darkGreen : null)),
                    subtitle: Text('${lang['name']} • ${lang['edition']}', style: const TextStyle(fontSize: 11)),
                    trailing: isSel ? const Icon(Icons.check_circle_rounded, color: darkGreen, size: 20) : null,
                    onTap: () => widget.onSelect(code),
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(AppLang.t('close'))),
      ],
    );
  }
}
class _BottomMenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _BottomMenuTile({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isActive ? Colors.white : Colors.white54;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IslamicPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withOpacity(0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;

    const spacing = 36.0;
    for (double x = size.width * 0.42; x < size.width + spacing; x += spacing) {
      for (double y = 0; y < size.height + spacing; y += spacing) {
        final c = Offset(x, y);
        canvas.drawCircle(c, 13, p);
        final path = Path();
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          final r = i.isEven ? 15.0 : 7.0;
          final pt = Offset(c.dx + r * math.cos(a), c.dy + r * math.sin(a));
          if (i == 0) {
            path.moveTo(pt.dx, pt.dy);
          } else {
            path.lineTo(pt.dx, pt.dy);
          }
        }
        path.close();
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../../core/services/adhan_scheduler.dart';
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
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadInitialData();
    AdhanScheduler.syncLocationAndSchedule(context: context);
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
      _isLoading = false;
    });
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
              Text('Mengunduh Qari $reciterName\nQS. ${surah.nameLatin} ($done/$total ayat)', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 16),
              LinearProgressIndicator(value: total > 0 ? done / total : 0),
              const SizedBox(height: 8),
              Text('$pct% selesai', style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
            actions: [TextButton(onPressed: () { closed = true; Navigator.pop(ctx); }, child: const Text('Latar Belakang'))],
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('QS. ${surah.nameLatin} selesai diunduh untuk offline')));
      }
    }
  }

  Future<void> _confirmExitApp() async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Aplikasi?'),
        content: const Text('Apakah Anda yakin ingin keluar dari Al-Qur\'an Digital?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Keluar')),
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
  void dispose() {
    _tabController.dispose();
    _filterCtrl.dispose();
    super.dispose();
  }

  Widget _buildLastReadBanner() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _openLastRead,
        child: Container(
          width: double.infinity,
          height: 92,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_darkGreen, Color(0xFF2E7D5B)]),
            borderRadius: BorderRadius.circular(14),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _IslamicPatternPainter())),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('Terakhir Baca', style: TextStyle(color: Colors.white70, fontSize: 11)),
                          const SizedBox(height: 2),
                          Text(
                            'QS. $_lastSurahName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Ayat $_lastVerseNumber',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                      child: const Text('Lanjutkan →', style: TextStyle(color: _darkGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryTabBody() {
    if (_bottomNavIndex == 1) {
      return const PrayerQiblaPage(embedded: true);
    }
    if (_bottomNavIndex == 2) {
      return const PlaylistPage(embedded: true);
    }
    return const DoaDzikirPage(embedded: true);
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final filteredSurahs = _surahQuery.isEmpty
        ? _surahs
        : _surahs.where((s) => _matchesSmartSurah(s, _surahQuery)).toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_showSurahFilter) {
          setState(() { _showSurahFilter = false; _filterCtrl.clear(); _surahQuery = ''; });
        } else if (_bottomNavIndex != 0) {
          setState(() => _bottomNavIndex = 0);
        } else if (_tabController.index != 0) {
          _tabController.animateTo(0);
        } else {
          _confirmExitApp();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 50,
          backgroundColor: _darkGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text(
            'Al-Qur\'an Digital',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          actions: [
            IconButton(
              icon: Icon(
                Theme.of(context).brightness == Brightness.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                size: 20,
              ),
              tooltip: 'Mode Baca (Tema)',
              onPressed: widget.onToggleTheme,
            ),
            IconButton(
              icon: const Icon(Icons.search_rounded, size: 21),
              tooltip: 'Pencarian',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchPage())),
            ),
            IconButton(
              icon: const Icon(Icons.info_outline_rounded, size: 20),
              tooltip: 'Info & Panduan',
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
                    final activeVNum = QuranAudioService.instance.currentVerse.value;
                    final sObj = _surahs.firstWhere((s) => s.id == activeSId, orElse: () => Surah(id: activeSId, nameArabic: '', nameLatin: 'Surat $activeSId', translationId: '', revelationPlace: '', totalVerses: 7));
                    return InkWell(
                      onTap: () => _openSurahById(activeSId, sObj.nameLatin, verseNumber: activeVNum),
                      child: Container(
                        width: double.infinity,
                        color: const Color(0xFF2E7D5B),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                        child: Row(children: [
                          const Icon(Icons.volume_up_rounded, color: Colors.white, size: 17),
                          const SizedBox(width: 8),
                          Expanded(child: Text('Sedang Memutar: QS. ${sObj.nameLatin} Ayat $activeVNum', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold))),
                          const Text('Kembali ➔', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        ]),
                      ),
                    );
                  },
                ),
                if (!_showSurahFilter && _bottomNavIndex == 0) _buildLastReadBanner(),
                if (_bottomNavIndex == 0) ...[
                  SizedBox(
                    height: 36,
                    child: TabBar(
                      controller: _tabController,
                      indicatorColor: _darkGreen,
                      indicatorWeight: 2.5,
                      labelColor: _darkGreen,
                      unselectedLabelColor: Colors.grey,
                      labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      onTap: (idx) {
                        if (idx == 0 && _tabController.indexIsChanging == false) {
                          setState(() => _showSurahFilter = !_showSurahFilter);
                        }
                      },
                      tabs: const [
                        Tab(text: 'Surah'),
                        Tab(text: 'Juz'),
                        Tab(text: 'Bookmark'),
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
                              hintText: 'Filter cepat surat (mis. Kahfi, 18)...',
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
                                      backgroundColor: primary.withOpacity(0.1),
                                      child: Text('${surah.id}', style: TextStyle(color: primary, fontWeight: FontWeight.bold, fontSize: 12)),
                                    ),
                                    title: Text(surah.nameLatin, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                    subtitle: Text('${surah.revelationPlace.toUpperCase()} • ${surah.totalVerses} AYAT', style: const TextStyle(fontSize: 11)),
                                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                      Text(vocalizedName, style: TextStyle(fontFamily: 'LPMQ', fontSize: 20, fontWeight: FontWeight.w500, color: primary)),
                                      const SizedBox(width: 8),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () => _startDownloadSurah(surah),
                                        child: Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: isDownloading
                                              ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: primary))
                                              : Icon(isDone ? Icons.check_circle_rounded : Icons.download_for_offline_outlined, size: 21, color: isDone ? Colors.green : Colors.grey[600]),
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
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: _juzList.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final item = _juzList[index];
                          return ListTile(
                            leading: CircleAvatar(backgroundColor: primary.withOpacity(0.1), child: Text('${item['juz']}', style: TextStyle(color: primary, fontWeight: FontWeight.bold))),
                            title: Text('Juz ${item['juz']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('Mulai di ${item['surahName']} • Ayat ${item['ayah']}'),
                            onTap: () => _openSurahById(item['surahId'], item['surahName'], verseNumber: item['ayah']),
                          );
                        },
                      ),
                      _bookmarks.isEmpty
                          ? const Center(child: Text('Belum ada ayat yang ditandai.', style: TextStyle(color: Colors.grey)))
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              itemCount: _bookmarks.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final parts = _bookmarks[index].split(':');
                                final sId = int.tryParse(parts[0]) ?? 1;
                                final vNum = int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1;
                                final surahObj = _surahs.firstWhere((s) => s.id == sId, orElse: () => Surah(id: sId, nameArabic: '', nameLatin: 'Surat $sId', translationId: '', revelationPlace: '', totalVerses: 7));
                                return ListTile(
                                  leading: const Icon(Icons.bookmark, color: _darkGreen),
                                  title: Text('${surahObj.nameLatin} • Ayat $vNum', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  onTap: () => _openSurahById(sId, surahObj.nameLatin, verseNumber: vNum),
                                );
                              },
                            ),
                    ]),
                  ),
                ] else
                  Expanded(child: _buildSecondaryTabBody()),
              ]),
        bottomNavigationBar: Container(
          color: _darkGreen,
          child: SafeArea(
            top: false,
            child: SizedBox(
              height: 60,
              child: Row(
                children: [
                  _BottomMenuTile(
                    iconWidget: Icon(Icons.menu_book_rounded, color: _bottomNavIndex == 0 ? Colors.white : Colors.white54, size: 22),
                    label: 'Al-Qur\'an',
                    isActive: _bottomNavIndex == 0,
                    onTap: () => setState(() => _bottomNavIndex = 0),
                  ),
                  _BottomMenuTile(
                    iconWidget: _SalatIcon(color: _bottomNavIndex == 1 ? Colors.white : Colors.white54, size: 22),
                    label: 'Shalat',
                    isActive: _bottomNavIndex == 1,
                    onTap: () => setState(() => _bottomNavIndex = 1),
                  ),
                  _BottomMenuTile(
                    iconWidget: Icon(Icons.headphones_rounded, color: _bottomNavIndex == 2 ? Colors.white : Colors.white54, size: 22),
                    label: 'Playlist',
                    isActive: _bottomNavIndex == 2,
                    onTap: () => setState(() => _bottomNavIndex = 2),
                  ),
                  _BottomMenuTile(
                    iconWidget: Icon(Icons.explore_rounded, color: _bottomNavIndex == 3 ? Colors.white : Colors.white54, size: 22),
                    label: 'Arah Kiblat',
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

class _BottomMenuTile extends StatelessWidget {
  final Widget iconWidget;
  final String label;
  final bool isActive;
  final VoidCallback onTap;

  const _BottomMenuTile({
    required this.iconWidget,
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
            iconWidget,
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

class _SalatIcon extends StatelessWidget {
  final Color color;
  final double size;
  const _SalatIcon({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size(size, size), painter: _SalatPainter(color));
  }
}

class _SalatPainter extends CustomPainter {
  final Color color;
  _SalatPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fillPaint = Paint()..color = color..style = PaintingStyle.fill;
    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Lengkung kubah / mihrab di sisi kiri
    final mihrab = Path()
      ..moveTo(w * 0.16, h * 0.85)
      ..lineTo(w * 0.16, h * 0.42)
      ..quadraticBezierTo(w * 0.16, h * 0.22, w * 0.34, h * 0.14)
      ..quadraticBezierTo(w * 0.50, h * 0.22, w * 0.50, h * 0.34);
    canvas.drawPath(mihrab, strokePaint);

    // Kepala orang sujud
    canvas.drawCircle(Offset(w * 0.35, h * 0.76), w * 0.10, fillPaint);

    // Tubuh & kaki posisi sujud menghadap ke kiri
    final sujudBody = Path()
      ..moveTo(w * 0.45, h * 0.74)
      ..quadraticBezierTo(w * 0.62, h * 0.42, w * 0.76, h * 0.64)
      ..lineTo(w * 0.64, h * 0.84)
      ..lineTo(w * 0.84, h * 0.84);
    canvas.drawPath(sujudBody, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SalatPainter oldDelegate) => oldDelegate.color != color;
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
  bool shouldRepaint(covariant _IslamicPatternPainter oldDelegate) => false;
}

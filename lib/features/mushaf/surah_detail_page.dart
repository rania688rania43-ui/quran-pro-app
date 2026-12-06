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
  void _showReadingSettings() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Pengaturan Tampilan Baca', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('Ukuran Huruf Arab'),
                  Expanded(
                    child: Slider(
                      value: _arabicFontSize,
                      min: 22,
                      max: 42,
                      divisions: 10,
                      onChanged: (val) async {
                        setModalState(() => _arabicFontSize = val);
                        setState(() => _arabicFontSize = val);
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setDouble('arabic_font_size', val);
                      },
                    ),
                  ),
                  Text('${_arabicFontSize.round()}'),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tampilkan Terjemahan Indonesia'),
                subtitle: const Text('Matikan untuk fokus mushaf Arab murni'),
                value: _showTranslation,
                onChanged: (val) async {
                  setModalState(() => _showTranslation = val);
                  setState(() => _showTranslation = val);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('show_translation', val);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSurahHeader(Color primary) {
    final showBasmalah = widget.surah.id != 1 && widget.surah.id != 9;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Text(widget.surah.nameArabic, style: const TextStyle(fontFamily: 'LPMQ', fontSize: 32, color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text('${widget.surah.nameLatin} • ${widget.surah.translationId}', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('${widget.surah.revelationPlace.toUpperCase()} • ${widget.surah.totalVerses} AYAT', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          if (showBasmalah) ...[
            const Divider(color: Colors.white24, height: 24),
            const Text('بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ', style: TextStyle(fontFamily: 'LPMQ', fontSize: 26, color: Colors.white)),
          ],
        ],
      ),
    );
  }
    @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final activeVerse = QuranAudioService.instance.playingVerse.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.surah.nameLatin, style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.play_circle_outline_rounded),
            tooltip: 'Putar dari Ayat 1',
            onPressed: () => QuranAudioService.instance.playSurahFromVerse(widget.surah.id, 1, widget.surah.totalVerses),
          ),
          IconButton(icon: const Icon(Icons.tune_rounded), tooltip: 'Pengaturan Baca', onPressed: _showReadingSettings),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.only(bottom: 100),
              itemCount: _verses.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) return _buildSurahHeader(primary);
                final verse = _verses[index - 1];
                final isCurrent = activeVerse == verse.verseNumber;
                final isBookmarked = _bookmarks.contains('${widget.surah.id}:${verse.verseNumber}');

                return InkWell(
                  key: _verseKeys[verse.verseNumber],
                  onTap: () => _saveLastRead(verse.verseNumber),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                    decoration: BoxDecoration(
                      color: isCurrent ? primary.withOpacity(0.12) : Colors.transparent,
                      border: Border(bottom: BorderSide(color: Colors.grey.withOpacity(0.18))),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 15,
                              backgroundColor: isCurrent ? primary : primary.withOpacity(0.12),
                              child: Text('${verse.verseNumber}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isCurrent ? Colors.white : primary)),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: Icon(isCurrent ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded, color: primary),
                              onPressed: () => QuranAudioService.instance.playSurahFromVerse(widget.surah.id, verse.verseNumber, widget.surah.totalVerses),
                            ),
                            IconButton(
                              icon: Icon(isBookmarked ? Icons.bookmark : Icons.bookmark_border, color: primary),
                              onPressed: () => _toggleBookmark(verse.verseNumber),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(verse.textUthmani, textAlign: TextAlign.right, textDirection: TextDirection.rtl, style: TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 1.9)),
                        if (_showTranslation) ...[
                          const SizedBox(height: 12),
                          Text(verse.translationId, style: const TextStyle(fontSize: 14, height: 1.5)),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
      bottomNavigationBar: activeVerse == null
          ? null
          : Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, -2))]),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('QS. ${widget.surah.nameLatin} : Ayat $activeVerse', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 13)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ValueListenableBuilder<int>(
                          valueListenable: QuranAudioService.instance.repeatTarget,
                          builder: (_, target, __) => TextButton(
                            onPressed: QuranAudioService.instance.cycleRepeatMode,
                            child: Text(target == 0 ? '∞' : '${target}x', style: TextStyle(fontWeight: FontWeight.bold, color: primary)),
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: QuranAudioService.instance.playPrevious),
                        ValueListenableBuilder<bool>(
                          valueListenable: QuranAudioService.instance.isPlaying,
                          builder: (_, playing, __) => IconButton(
                            iconSize: 36,
                            icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded, color: primary),
                            onPressed: QuranAudioService.instance.togglePauseResume,
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: QuranAudioService.instance.playNext),
                        IconButton(icon: const Icon(Icons.stop_rounded), onPressed: QuranAudioService.instance.stop),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

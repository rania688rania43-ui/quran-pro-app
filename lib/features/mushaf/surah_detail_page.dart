import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../../core/utils/tajwid_helper.dart';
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
  bool _tajwidEnabled = true; // Default aktif
  bool _showTranslation = true; // Default aktif
  bool _showLatin = false; // Default nonaktif, bisa dinyalakan di pengaturan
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
      _tajwidEnabled = prefs.getBool('tajwid_enabled') ?? true;
      _showTranslation = prefs.getBool('show_translation') ?? true;
      _showLatin = prefs.getBool('show_latin') ?? false;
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
      _saveLastRead(verseNum, notify: false);
    }
  }

  Future<void> _saveLastRead(int verseNumber, {bool notify = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_surah_id', widget.surah.id);
    await prefs.setString('last_surah_name', widget.surah.nameLatin);
    await prefs.setInt('last_verse_number', verseNumber);
    if (notify && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ditandai terakhir baca: ${widget.surah.nameLatin} Ayat $verseNumber')),
      );
    }
  }

  Future<void> _toggleBookmark(int verseNumber) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '${widget.surah.id}:$verseNumber';
    final added = !_bookmarks.contains(key);
    setState(() {
      added ? _bookmarks.add(key) : _bookmarks.remove(key);
    });
    await prefs.setStringList('bookmarks', _bookmarks);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(added ? 'Ayat $verseNumber ditambah ke Bookmark' : 'Bookmark Ayat $verseNumber dihapus')),
      );
    }
  }

  @override
  void dispose() {
    QuranAudioService.instance.playingVerse.removeListener(_onPlayingVerseChanged);
    _scrollController.dispose();
    super.dispose();
  }
  void _showVerseActions(Verse verse) {
    final isBookmarked = _bookmarks.contains('${widget.surah.id}:${verse.verseNumber}');
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('QS. ${widget.surah.nameLatin} : Ayat ${verse.verseNumber}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Putar Murottal'),
              onTap: () {
                Navigator.pop(context);
                QuranAudioService.instance.playSurahFromVerse(widget.surah.id, verse.verseNumber, widget.surah.totalVerses);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: const Text('Salin Ayat & Terjemahan'),
              onTap: () {
                Navigator.pop(context);
                Clipboard.setData(ClipboardData(text: '${verse.textUthmani}\n${verse.translationId} (QS. ${widget.surah.nameLatin}: ${verse.verseNumber})'));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ayat berhasil disalin')));
              },
            ),
            ListTile(
              leading: Icon(isBookmarked ? Icons.bookmark_remove : Icons.bookmark_add_outlined),
              title: Text(isBookmarked ? 'Hapus dari Bookmark' : 'Tambah ke Bookmark'),
              onTap: () {
                Navigator.pop(context);
                _toggleBookmark(verse.verseNumber);
              },
            ),
            ListTile(
              leading: const Icon(Icons.push_pin_outlined),
              title: const Text('Tandai Terakhir Baca'),
              onTap: () {
                Navigator.pop(context);
                _saveLastRead(verse.verseNumber, notify: true);
              },
            ),
          ],
        ),
      ),
    );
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
              const SizedBox(height: 12),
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
                title: const Text('Tajwid Berwarna'),
                subtitle: const Text('Tandai warna Ghunnah, Ikhfa, Idgham, Iqlab & Qalqalah'),
                value: _tajwidEnabled,
                onChanged: (val) async {
                  setModalState(() => _tajwidEnabled = val);
                  setState(() => _tajwidEnabled = val);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('tajwid_enabled', val);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tampilkan Teks Latin'),
                value: _showLatin,
                onChanged: (val) async {
                  setModalState(() => _showLatin = val);
                  setState(() => _showLatin = val);
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('show_latin', val);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tampilkan Terjemahan Indonesia'),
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
  Widget _buildSurahHeader() {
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
    final defaultArabicColor = Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.surah.nameLatin, style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.play_circle_outline_rounded),
            onPressed: () => QuranAudioService.instance.playSurahFromVerse(widget.surah.id, 1, widget.surah.totalVerses),
          ),
          IconButton(icon: const Icon(Icons.tune_rounded), onPressed: _showReadingSettings),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.only(bottom: 100),
              itemCount: _verses.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) return _buildSurahHeader();
                final verse = _verses[index - 1];
                final isCurrent = activeVerse == verse.verseNumber;
                final isBookmarked = _bookmarks.contains('${widget.surah.id}:${verse.verseNumber}');
                final baseStyle = TextStyle(fontFamily: 'LPMQ', fontSize: _arabicFontSize, height: 1.9, color: defaultArabicColor);

                return InkWell(
                  key: _verseKeys[verse.verseNumber],
                  onTap: () => _showVerseActions(verse),
                  onLongPress: () => _showVerseActions(verse),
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
                        RichText(
                          textAlign: TextAlign.right,
                          textDirection: TextDirection.rtl,
                          text: TextSpan(children: TajwidHelper.buildTajwidSpans(verse.textUthmani, baseStyle, _tajwidEnabled)),
                        ),
                        if (_showLatin) ...[
                          const SizedBox(height: 10),
                          Text(TajwidHelper.toLatin(verse.textUthmani), style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: primary)),
                        ],
                        if (_showTranslation) ...[
                          const SizedBox(height: 10),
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
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, -2))]),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('QS. ${widget.surah.nameLatin} : Ayat $activeVerse', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 13)),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        ValueListenableBuilder<double>(
                          valueListenable: QuranAudioService.instance.playbackSpeed,
                          builder: (_, speed, __) => TextButton(
                            onPressed: QuranAudioService.instance.cycleSpeed,
                            child: Text('${speed}x', style: TextStyle(fontWeight: FontWeight.bold, color: primary)),
                          ),
                        ),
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

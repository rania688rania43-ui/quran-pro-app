import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../audio_player/audio_service.dart';

class PlaylistPage extends StatefulWidget {
  const PlaylistPage({super.key});

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  List<Surah> _allSurahs = [];
  List<Map<String, dynamic>> _customPlaylists = [];

  static final List<Map<String, dynamic>> _presetPlaylists = [
    {
      'title': 'Ayat Perlindungan & Ruqyah Syar\'iyyah',
      'subtitle': 'Al-Fatihah, Ayat Kursi, Al-Baqarah 285-286, Al-Ikhlas, Al-Falaq, An-Nas',
      'segments': [
        {'surahId': 1, 'surahName': 'Al-Fatihah', 'start': 1, 'end': 7, 'repeat': 1},
        {'surahId': 2, 'surahName': 'Al-Baqarah (Ayat Kursi)', 'start': 255, 'end': 255, 'repeat': 1},
        {'surahId': 2, 'surahName': 'Al-Baqarah (285-286)', 'start': 285, 'end': 286, 'repeat': 1},
        {'surahId': 112, 'surahName': 'Al-Ikhlas', 'start': 1, 'end': 4, 'repeat': 3},
        {'surahId': 113, 'surahName': 'Al-Falaq', 'start': 1, 'end': 5, 'repeat': 3},
        {'surahId': 114, 'surahName': 'An-Nas', 'start': 1, 'end': 6, 'repeat': 3},
      ],
    },
    {
      'title': 'Sunnah Malam Jum\'at & Sebelum Tidur',
      'subtitle': 'Al-Kahf (Ayat 1-10) & Al-Mulk (Full 30 Ayat)',
      'segments': [
        {'surahId': 18, 'surahName': 'Al-Kahf (1-10)', 'start': 1, 'end': 10, 'repeat': 1},
        {'surahId': 67, 'surahName': 'Al-Mulk (Full)', 'start': 1, 'end': 30, 'repeat': 1},
      ],
    },
    {
      'title': 'Pembuka Rezeki & Keberkahan Pagi',
      'subtitle': 'Al-Waqi\'ah (Full 96 Ayat) & Ar-Rahman (Full 78 Ayat)',
      'segments': [
        {'surahId': 56, 'surahName': 'Al-Waqi\'ah (Full)', 'start': 1, 'end': 96, 'repeat': 1},
        {'surahId': 55, 'surahName': 'Ar-Rahman (Full)', 'start': 1, 'end': 78, 'repeat': 1},
      ],
    },
    {
      'title': 'Hafalan Juz \'Amma (Ad-Dhuha s/d An-Nas)',
      'subtitle': 'Surat-surat pendek pilihan untuk muraja\'ah harian',
      'segments': [
        {'surahId': 93, 'surahName': 'Ad-Dhuha', 'start': 1, 'end': 11, 'repeat': 1},
        {'surahId': 94, 'surahName': 'Asy-Syarh', 'start': 1, 'end': 8, 'repeat': 1},
        {'surahId': 95, 'surahName': 'At-Tin', 'start': 1, 'end': 8, 'repeat': 1},
        {'surahId': 97, 'surahName': 'Al-Qadr', 'start': 1, 'end': 5, 'repeat': 1},
        {'surahId': 103, 'surahName': 'Al-\'Asr', 'start': 1, 'end': 3, 'repeat': 1},
        {'surahId': 108, 'surahName': 'Al-Kautsar', 'start': 1, 'end': 3, 'repeat': 1},
      ],
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final surahs = await DatabaseHelper.instance.getAllSurahs();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('custom_playlists') ?? [];
    if (!mounted) return;
    setState(() {
      _allSurahs = surahs;
      _customPlaylists = raw.map((e) => jsonDecode(e) as Map<String, dynamic>).toList();
    });
  }
  Future<void> _playPlaylist(Map<String, dynamic> pl) async {
    final segs = (pl['segments'] as List).map((m) => PlaylistSegment(
      surahId: m['surahId'] as int,
      surahName: m['surahName'] as String,
      startVerse: m['start'] as int,
      endVerse: m['end'] as int,
      repeatCount: (m['repeat'] as int?) ?? 1,
    )).toList();
    await QuranAudioService.instance.playPlaylistQueue(segs);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Memutar Playlist: ${pl['title']}')));
    }
  }

  void _openCreateDialog() {
    final titleCtrl = TextEditingController();
    final List<Map<String, dynamic>> drafts = [];
    int selSurah = 1;
    bool isFull = true;
    int startV = 1;
    int endV = 7;
    int rep = 1;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final maxV = QuranAudioService.surahVerseCounts[selSurah - 1];
          final surahObj = _allSurahs.firstWhere((s) => s.id == selSurah, orElse: () => Surah(id: selSurah, nameArabic: '', nameLatin: 'Surah $selSurah', translationId: '', revelationPlace: '', totalVerses: maxV));
          return AlertDialog(
            title: const Text('Buat Playlist Baru'),
            content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Nama Playlist (mis. Hafalan Pagi)', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: selSurah,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Pilih Surat', border: OutlineInputBorder()),
                    items: _allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}'))).toList(),
                    onChanged: (v) => setDlgState(() { selSurah = v ?? 1; startV = 1; endV = QuranAudioService.surahVerseCounts[selSurah - 1]; }),
                  ),
                  SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Putar Full 1 Surat'), value: isFull, onChanged: (v) => setDlgState(() { isFull = v; if (v) { startV = 1; endV = maxV; } })),
                  if (!isFull) Row(children: [
                    Expanded(child: DropdownButton<int>(isExpanded: true, value: startV.clamp(1, maxV), items: List.generate(maxV, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('Ayat $v'))).toList(), onChanged: (v) => setDlgState(() => startV = v ?? 1))),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('s/d')),
                    Expanded(child: DropdownButton<int>(isExpanded: true, value: endV.clamp(startV, maxV), items: List.generate(maxV - startV + 1, (i) => startV + i).map((v) => DropdownMenuItem(value: v, child: Text('Ayat $v'))).toList(), onChanged: (v) => setDlgState(() => endV = v ?? maxV))),
                  ]),
                  Row(children: [
                    const Text('Ulangi: '),
                    DropdownButton<int>(value: rep, items: [1, 2, 3, 5, 10].map((r) => DropdownMenuItem(value: r, child: Text('${r}x'))).toList(), onChanged: (v) => setDlgState(() => rep = v ?? 1)),
                    const Spacer(),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Tambah'),
                      onPressed: () => setDlgState(() {
                        drafts.add({'surahId': selSurah, 'surahName': surahObj.nameLatin, 'start': isFull ? 1 : startV, 'end': isFull ? maxV : endV, 'repeat': rep});
                      }),
                    ),
                  ]),
                  if (drafts.isNotEmpty) ...[
                    const Divider(),
                    ...drafts.map((d) => Text('• ${d['surahName']} (Ayat ${d['start']}-${d['end']}, ${d['repeat']}x)', style: const TextStyle(fontSize: 12))),
                  ],
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
              ElevatedButton(
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty || drafts.isEmpty) return;
                  final newPl = {'title': titleCtrl.text.trim(), 'subtitle': '${drafts.length} bacaan pilihan', 'segments': drafts};
                  final prefs = await SharedPreferences.getInstance();
                  _customPlaylists.add(newPl);
                  await prefs.setStringList('custom_playlists', _customPlaylists.map((e) => jsonEncode(e)).toList());
                  if (ctx.mounted) Navigator.pop(ctx);
                  setState(() {});
                },
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final all = [..._customPlaylists, ..._presetPlaylists];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E5641),
        foregroundColor: Colors.white,
        title: const Text('Playlist Murottal & Hafalan', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [IconButton(icon: const Icon(Icons.add_circle_outline_rounded), tooltip: 'Buat Playlist Baru', onPressed: _openCreateDialog)],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: all.length,
        itemBuilder: (context, index) {
          final pl = all[index];
          final isCustom = index < _customPlaylists.length;
          final segList = (pl['segments'] as List);
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(backgroundColor: primary.withOpacity(0.12), child: Icon(isCustom ? Icons.playlist_add_check_rounded : Icons.queue_music_rounded, color: primary)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(pl['title'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                    Text(pl['subtitle'], style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                  ])),
                  IconButton(
                    icon: Icon(Icons.play_circle_filled_rounded, color: primary, size: 40),
                    onPressed: () async {
                      await _playPlaylist(pl);
                      if (mounted) setState(() {});
                    },
                  ),
                  if (isCustom)
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                      onPressed: () async {
                        final prefs = await SharedPreferences.getInstance();
                        _customPlaylists.removeAt(index);
                        await prefs.setStringList('custom_playlists', _customPlaylists.map((e) => jsonEncode(e)).toList());
                        setState(() {});
                      },
                    ),
                ]),
                const Divider(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: segList.map((s) => Chip(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    label: Text('${s['surahName']} (${s['start']}-${s['end']}) • ${s['repeat'] ?? 1}x', style: const TextStyle(fontSize: 11)),
                  )).toList(),
                ),
              ]),
            ),
          );
        },
      ),
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: QuranAudioService.instance.isPlayerVisible,
        builder: (_, visible, __) {
          if (!visible) return const SizedBox.shrink();
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor, boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, -2))]),
            child: SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
              ValueListenableBuilder<int>(
                valueListenable: QuranAudioService.instance.currentVerse,
                builder: (_, vNum, __) {
                  final sId = QuranAudioService.instance.currentSurahId.value;
                  final sName = _allSurahs.firstWhere((s) => s.id == sId, orElse: () => Surah(id: sId, nameArabic: '', nameLatin: 'Surah $sId', translationId: '', revelationPlace: '', totalVerses: 7)).nameLatin;
                  return Text('Sedang Dibaca: QS. $sName : Ayat $vNum • ${QuranAudioService.instance.selectedReciter.value.name}', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12));
                },
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                PopupMenuButton<ReciterOption>(
                  tooltip: 'Pilih Qari',
                  onSelected: (r) async { await QuranAudioService.instance.setReciter(r); if (mounted) setState(() {}); },
                  itemBuilder: (_) => QuranAudioService.reciters.map((r) => PopupMenuItem(value: r, child: Text(r.name))).toList(),
                  child: Column(children: [const Text('Qari', style: TextStyle(fontSize: 9, color: Colors.grey)), Icon(Icons.record_voice_over_rounded, size: 18, color: primary)]),
                ),
                ValueListenableBuilder<double>(
                  valueListenable: QuranAudioService.instance.playbackSpeed,
                  builder: (_, spd, __) => PopupMenuButton<double>(
                    onSelected: (v) async { await QuranAudioService.instance.setSpeed(v); if (mounted) setState(() {}); },
                    itemBuilder: (_) => [0.75, 1.0, 1.25, 1.5].map((s) => PopupMenuItem(value: s, child: Text('${s}x'))).toList(),
                    child: Column(children: [const Text('Kecepatan', style: TextStyle(fontSize: 9, color: Colors.grey)), Text('${spd}x', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12))]),
                  ),
                ),
                ValueListenableBuilder<int>(
                  valueListenable: QuranAudioService.instance.playlistRepeatTarget,
                  builder: (_, rep, __) => PopupMenuButton<int>(
                    onSelected: (v) { QuranAudioService.instance.playlistRepeatTarget.value = v; setState(() {}); },
                    itemBuilder: (_) => [{'l': '1x', 'v': 1}, {'l': '2x', 'v': 2}, {'l': '3x', 'v': 3}, {'l': 'Terus (∞)', 'v': 0}].map((o) => PopupMenuItem(value: o['v'] as int, child: Text(o['l'] as String))).toList(),
                    child: Column(children: [const Text('Ulang', style: TextStyle(fontSize: 9, color: Colors.grey)), Text(rep == 0 ? 'Terus' : '${rep}x', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12))]),
                  ),
                ),
                IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: QuranAudioService.instance.skipToPrevious),
                ValueListenableBuilder<bool>(
                  valueListenable: QuranAudioService.instance.isPlaying,
                  builder: (_, playing, __) => IconButton(iconSize: 34, icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded, color: primary), onPressed: QuranAudioService.instance.togglePlayPause),
                ),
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

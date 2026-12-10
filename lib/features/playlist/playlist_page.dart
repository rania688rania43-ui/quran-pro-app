import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../audio_player/audio_service.dart';

class PlaylistPage extends StatefulWidget {
  final bool embedded;
  const PlaylistPage({super.key, this.embedded = false});

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  List<Surah> _allSurahs = [];
  List<Map<String, dynamic>> _customPlaylists = [];

  static const Color _darkGreen = Color(0xFF1E5641);

  static final List<Map<String, dynamic>> _presetPlaylists = [
    {
      'title': 'Ayat Perlindungan & Ruqyah Syar\'iyyah',
      'subtitle': '6 bacaan • Al-Fatihah, Ayat Kursi, 3 Qul',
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
      'subtitle': '2 bacaan • Al-Kahf (1-10) & Al-Mulk (Full)',
      'segments': [
        {'surahId': 18, 'surahName': 'Al-Kahf (1-10)', 'start': 1, 'end': 10, 'repeat': 1},
        {'surahId': 67, 'surahName': 'Al-Mulk (Full)', 'start': 1, 'end': 30, 'repeat': 1},
      ],
    },
    {
      'title': 'Pembuka Rezeki & Keberkahan Pagi',
      'subtitle': '2 bacaan • Al-Waqi\'ah & Ar-Rahman (Full)',
      'segments': [
        {'surahId': 56, 'surahName': 'Al-Waqi\'ah (Full)', 'start': 1, 'end': 96, 'repeat': 1},
        {'surahId': 55, 'surahName': 'Ar-Rahman (Full)', 'start': 1, 'end': 78, 'repeat': 1},
      ],
    },
    {
      'title': 'Hafalan Juz \'Amma (Surat Pendek)',
      'subtitle': '6 bacaan • Ad-Dhuha s/d Al-Kautsar',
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
    if (mounted) setState(() {});
  }

  void _showPlaylistDetailsPopup(Map<String, dynamic> pl, int? customIndex) {
    final segList = (pl['segments'] as List);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(pl['title'], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
              if (customIndex != null)
                IconButton(
                  icon: const Icon(Icons.edit_rounded, color: Colors.blue),
                  tooltip: 'Edit Playlist',
                  onPressed: () { Navigator.pop(ctx); _openPlaylistEditor(editIndex: customIndex); },
                ),
            ]),
            const Divider(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: segList.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final s = segList[i];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(radius: 13, child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
                    title: Text(s['surahName'], style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Ayat ${s['start']} s/d ${s['end']} • Ulang ${s['repeat'] ?? 1}x • Ketuk untuk putar dari sini'),
                    trailing: const Icon(Icons.play_arrow_rounded, color: _darkGreen),
                    onTap: () {
                      Navigator.pop(ctx);
                      _playPlaylist({'title': pl['title'], 'segments': segList.sublist(i)});
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _darkGreen, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Putar Playlist Ini'),
              onPressed: () { Navigator.pop(ctx); _playPlaylist(pl); },
            ),
          ]),
        ),
      ),
    );
  }

  void _openPlaylistEditor({int? editIndex}) {
    final existing = editIndex != null ? _customPlaylists[editIndex] : null;
    final titleCtrl = TextEditingController(text: existing != null ? existing['title'] as String : '');
    final List<Map<String, dynamic>> drafts = existing != null
        ? (existing['segments'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList()
        : [];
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
            title: Text(editIndex == null ? 'Buat Playlist Baru' : 'Edit Playlist'),
            content: SizedBox(
              width: 330,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'Nama Playlist', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: selSurah,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Tambah Surat', border: OutlineInputBorder()),
                    items: _allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}'))).toList(),
                    onChanged: (v) => setDlgState(() { selSurah = v ?? 1; startV = 1; endV = QuranAudioService.surahVerseCounts[selSurah - 1]; }),
                  ),
                  SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Full 1 Surat'), value: isFull, onChanged: (v) => setDlgState(() { isFull = v; if (v) { startV = 1; endV = maxV; } })),
                  if (!isFull) Row(children: [
                    Expanded(child: DropdownButton<int>(isExpanded: true, value: startV.clamp(1, maxV), items: List.generate(maxV, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('Ayat $v'))).toList(), onChanged: (v) => setDlgState(() => startV = v ?? 1))),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('s/d')),
                    Expanded(child: DropdownButton<int>(isExpanded: true, value: endV.clamp(startV, maxV), items: List.generate(maxV - startV + 1, (i) => startV + i).map((v) => DropdownMenuItem(value: v, child: Text('Ayat $v'))).toList(), onChanged: (v) => setDlgState(() => endV = v ?? maxV))),
                  ]),
                  Row(children: [
                    const Text('Ulang: '),
                    DropdownButton<int>(value: rep, items: [1, 2, 3, 5, 10].map((r) => DropdownMenuItem(value: r, child: Text('${r}x'))).toList(), onChanged: (v) => setDlgState(() => rep = v ?? 1)),
                    const Spacer(),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Masukkan'),
                      onPressed: () => setDlgState(() {
                        drafts.add({'surahId': selSurah, 'surahName': surahObj.nameLatin, 'start': isFull ? 1 : startV, 'end': isFull ? maxV : endV, 'repeat': rep});
                      }),
                    ),
                  ]),
                  if (drafts.isNotEmpty) ...[
                    const Divider(),
                    const Text('Daftar Bacaan (Ketuk X untuk hapus):', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ...drafts.asMap().entries.map((entry) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${entry.key + 1}. ${entry.value['surahName']} (${entry.value['start']}-${entry.value['end']}) • ${entry.value['repeat']}x', style: const TextStyle(fontSize: 12)),
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.red, size: 18),
                        onPressed: () => setDlgState(() => drafts.removeAt(entry.key)),
                      ),
                    )),
                  ],
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
              ElevatedButton(
                onPressed: () async {
                  if (titleCtrl.text.trim().isEmpty || drafts.isEmpty) return;
                  final updatedPl = {'title': titleCtrl.text.trim(), 'subtitle': '${drafts.length} bacaan • Ketuk untuk rincian', 'segments': drafts};
                  final prefs = await SharedPreferences.getInstance();
                  if (editIndex == null) {
                    _customPlaylists.add(updatedPl);
                  } else {
                    _customPlaylists[editIndex] = updatedPl;
                  }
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

  Widget _buildMiniPlayer(Color primary) {
    return ValueListenableBuilder<bool>(
      valueListenable: QuranAudioService.instance.isPlayerVisible,
      builder: (_, visible, __) {
        if (!visible) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(top: BorderSide(color: Colors.grey.withOpacity(0.2))),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ValueListenableBuilder<int>(
              valueListenable: QuranAudioService.instance.currentVerse,
              builder: (_, vNum, __) {
                final sId = QuranAudioService.instance.currentSurahId.value;
                final sName = _allSurahs.firstWhere((s) => s.id == sId, orElse: () => Surah(id: sId, nameArabic: '', nameLatin: 'Surah $sId', translationId: '', revelationPlace: '', totalVerses: 7)).nameLatin;
                return Text('Sedang Dibaca: QS. $sName : Ayat $vNum • ${QuranAudioService.instance.selectedReciter.value.name}', style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 11.5));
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
                builder: (_, playing, __) => IconButton(iconSize: 32, icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded, color: primary), onPressed: QuranAudioService.instance.togglePlayPause),
              ),
              IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: QuranAudioService.instance.skipToNext),
              IconButton(icon: const Icon(Icons.stop_rounded), onPressed: QuranAudioService.instance.stop),
            ]),
          ]),
        );
      },
    );
  }

  Widget _buildContent(Color primary) {
    final all = [..._customPlaylists, ..._presetPlaylists];
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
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
                Positioned.fill(child: CustomPaint(painter: _PlaylistPatternPainter())),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  child: Row(children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Murottal & Hafalan Pilihan', style: TextStyle(color: Colors.white70, fontSize: 11)),
                          SizedBox(height: 2),
                          Text('Playlist Audio Al-Qur\'an', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.bold)),
                          SizedBox(height: 2),
                          Text('Putar berulang atau buat daftar putar sendiri', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => _openPlaylistEditor(),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.add_rounded, color: _darkGreen, size: 15),
                          SizedBox(width: 2),
                          Text('Buat', style: TextStyle(color: _darkGreen, fontSize: 11, fontWeight: FontWeight.bold)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
      Expanded(
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          itemCount: all.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final pl = all[index];
            final isCustom = index < _customPlaylists.length;
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              leading: CircleAvatar(backgroundColor: primary.withOpacity(0.12), child: Icon(isCustom ? Icons.playlist_add_check_rounded : Icons.queue_music_rounded, color: primary)),
              title: Text(pl['title'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
              subtitle: Text(pl['subtitle'], style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
              onTap: () => _showPlaylistDetailsPopup(pl, isCustom ? index : null),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (isCustom) ...[
                  IconButton(icon: const Icon(Icons.edit_outlined, size: 19, color: Colors.blue), tooltip: 'Edit', onPressed: () => _openPlaylistEditor(editIndex: index)),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 19, color: Colors.redAccent),
                    tooltip: 'Hapus Playlist',
                    onPressed: () async {
                      final prefs = await SharedPreferences.getInstance();
                      _customPlaylists.removeAt(index);
                      await prefs.setStringList('custom_playlists', _customPlaylists.map((e) => jsonEncode(e)).toList());
                      setState(() {});
                    },
                  ),
                ],
                IconButton(icon: Icon(Icons.play_circle_filled_rounded, color: primary, size: 36), onPressed: () => _playPlaylist(pl)),
              ]),
            );
          },
        ),
      ),
      _buildMiniPlayer(primary),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    if (widget.embedded) {
      return _buildContent(primary);
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 50,
        backgroundColor: _darkGreen,
        foregroundColor: Colors.white,
        title: const Text('Playlist Murottal & Hafalan', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [IconButton(icon: const Icon(Icons.add_circle_outline_rounded), tooltip: 'Buat Playlist Baru', onPressed: () => _openPlaylistEditor())],
      ),
      body: _buildContent(primary),
    );
  }
}

class _PlaylistPatternPainter extends CustomPainter {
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
  bool shouldRepaint(covariant _PlaylistPatternPainter oldDelegate) => false;
}

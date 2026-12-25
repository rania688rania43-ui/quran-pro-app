import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/database/database_helper.dart';
import '../../core/localization/app_lang.dart';
import '../../core/models/quran_models.dart';
import '../audio_player/audio_service.dart';
import '../mushaf/surah_detail_page.dart';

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

  static List<Map<String, dynamic>> get _presetPlaylists => [
    {
      'title': AppLang.t('pl_1_t'),
      'subtitle': AppLang.t('pl_1_s'),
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
      'title': AppLang.t('pl_2_t'),
      'subtitle': AppLang.t('pl_2_s'),
      'segments': [
        {'surahId': 18, 'surahName': 'Al-Kahf (1-10)', 'start': 1, 'end': 10, 'repeat': 1},
        {'surahId': 67, 'surahName': 'Al-Mulk (Full)', 'start': 1, 'end': 30, 'repeat': 1},
      ],
    },
    {
      'title': AppLang.t('pl_3_t'),
      'subtitle': AppLang.t('pl_3_s'),
      'segments': [
        {'surahId': 56, 'surahName': 'Al-Waqi\'ah (Full)', 'start': 1, 'end': 96, 'repeat': 1},
        {'surahId': 55, 'surahName': 'Ar-Rahman (Full)', 'start': 1, 'end': 78, 'repeat': 1},
      ],
    },
    {
      'title': AppLang.t('pl_4_t'),
      'subtitle': AppLang.t('pl_4_s'),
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
    QuranAudioService.instance.isPlayerVisible.addListener(_onAudioChanged);
    QuranAudioService.instance.isPlaying.addListener(_onAudioChanged);
    QuranAudioService.instance.activePlaylistTitle.addListener(_onAudioChanged);
  }

  @override
  void dispose() {
    QuranAudioService.instance.isPlayerVisible.removeListener(_onAudioChanged);
    QuranAudioService.instance.isPlaying.removeListener(_onAudioChanged);
    QuranAudioService.instance.activePlaylistTitle.removeListener(_onAudioChanged);
    super.dispose();
  }

  void _onAudioChanged() {
    if (mounted) setState(() {});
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
  Future<void> _openSurahReader(int surahId, int verseNumber) async {
    final target = _allSurahs.firstWhere(
      (s) => s.id == surahId,
      orElse: () => Surah(id: surahId, nameArabic: '', nameLatin: 'Surah $surahId', translationId: '', revelationPlace: 'Mekah', totalVerses: 7),
    );
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SurahDetailPage(surah: target, initialVerse: verseNumber, fromPlaylist: true)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _playPlaylist(Map<String, dynamic> pl, {int startIndex = 0, bool openReader = true}) async {
    final segs = (pl['segments'] as List).map((m) => PlaylistSegment(
      surahId: m['surahId'] as int,
      surahName: m['surahName'] as String,
      startVerse: m['start'] as int,
      endVerse: m['end'] as int,
      repeatCount: (m['repeat'] as int?) ?? 1,
    )).toList();
    if (segs.isEmpty) return;
    final safeIdx = startIndex.clamp(0, segs.length - 1);
    final firstSeg = segs[safeIdx];
    final audio = QuranAudioService.instance;
    audio.currentSurahId.value = firstSeg.surahId;
    audio.currentVerse.value = firstSeg.startVerse;
    audio.isPlayerVisible.value = true;
    unawaited(audio.playPlaylistQueue(
      segs,
      playlistTitle: pl['title'] as String?,
      startIndex: safeIdx,
    ));
    if (mounted) setState(() {});
    if (openReader && mounted) {
      await _openSurahReader(firstSeg.surahId, firstSeg.startVerse);
    }
  }

  Future<void> _confirmDeletePlaylist(int customIndex, String title) async {
    final code = AppLang.currentCode.value;
    final dlgTitle = (code == 'id' || code == 'ms') ? 'Hapus Playlist' : 'Delete Playlist';
    final dlgBody = (code == 'id' || code == 'ms')
        ? 'Apakah Anda yakin ingin menghapus playlist "$title"?'
        : 'Are you sure you want to delete "$title"?';
    final deleteLabel = (code == 'id' || code == 'ms') ? 'Hapus' : 'Delete';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(dlgTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        content: Text(dlgBody, style: const TextStyle(height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLang.t('cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(deleteLabel, style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final prefs = await SharedPreferences.getInstance();
      _customPlaylists.removeAt(customIndex);
      await prefs.setStringList('custom_playlists', _customPlaylists.map((e) => jsonEncode(e)).toList());
      if (mounted) setState(() {});
    }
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
          child: ValueListenableBuilder<int>(
            valueListenable: QuranAudioService.instance.activeQueueIndex,
            builder: (_, qIdx, __) => ValueListenableBuilder<bool>(
              valueListenable: QuranAudioService.instance.isPlaying,
              builder: (_, playing, __) {
                final isPlActive = QuranAudioService.instance.isPlayerVisible.value &&
                    QuranAudioService.instance.activePlaylistTitle.value == pl['title'];
                return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Text(pl['title'], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
                    if (customIndex != null)
                      IconButton(
                        icon: Icon(Icons.edit_rounded, color: Colors.grey[700]),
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
                        final isSegActive = isPlActive && qIdx == i;
                        final brand = Theme.of(context).primaryColor;
                        final isDarkMode = Theme.of(context).brightness == Brightness.dark;
                        return ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          leading: CircleAvatar(
                            radius: 13,
                            backgroundColor: isSegActive ? brand : brand.withOpacity(0.14),
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isSegActive ? Colors.white : (isDarkMode ? Colors.white : brand)),
                            ),
                          ),
                          title: Text(
                            s['surahName'],
                            style: TextStyle(fontWeight: FontWeight.bold, color: isSegActive ? (isDarkMode ? Colors.white : brand) : null),
                          ),
                          subtitle: Text('${AppLang.t('verses')} ${s['start']} - ${s['end']} • ${s['repeat'] ?? 1}x'),
                          trailing: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              if (isSegActive) {
                                QuranAudioService.instance.togglePlayPause();
                              } else {
                                Navigator.pop(ctx);
                                _playPlaylist(pl, startIndex: i, openReader: true);
                              }
                            },
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: isSegActive ? brand : brand.withOpacity(0.14),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: isSegActive
                                  ? _EqualizerBars(isPlaying: playing, color: Colors.white)
                                  : Icon(Icons.play_arrow_rounded, color: isDarkMode ? Colors.white : brand, size: 22),
                            ),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            if (isSegActive) {
                              _openSurahReader(
                                QuranAudioService.instance.currentSurahId.value,
                                QuranAudioService.instance.currentVerse.value,
                              );
                            } else {
                              _playPlaylist(pl, startIndex: i, openReader: true);
                            }
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).primaryColor, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play'),
                    onPressed: () { Navigator.pop(ctx); _playPlaylist(pl, startIndex: 0, openReader: true); },
                  ),
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }
  void _openPlaylistEditor({int? editIndex}) {
    final existing = editIndex != null ? _customPlaylists[editIndex] : null;
    final titleCtrl = TextEditingController(text: existing != null ? existing['title'] as String : '');
    final searchCtrl = TextEditingController();
    String q = '';
    final Map<int, Map<String, dynamic>> picked = {};
    if (existing != null) {
      for (final raw in (existing['segments'] as List)) {
        final m = Map<String, dynamic>.from(raw as Map);
        final sId = m['surahId'] as int;
        final maxV = QuranAudioService.surahVerseCounts[sId - 1];
        picked[sId] = {
          'surahId': sId,
          'surahName': m['surahName'],
          'start': m['start'] ?? 1,
          'end': m['end'] ?? maxV,
          'repeat': m['repeat'] ?? 1,
          'isFull': (m['start'] ?? 1) == 1 && (m['end'] ?? maxV) == maxV,
        };
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final brand = Theme.of(context).primaryColor;
          final filtered = q.isEmpty
              ? _allSurahs
              : _allSurahs.where((s) => s.nameLatin.toLowerCase().contains(q.toLowerCase()) || '${s.id}' == q.trim()).toList();
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 6),
            contentPadding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
            title: Text(editIndex == null ? AppLang.t('create_btn') : 'Edit Playlist', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: 340,
              height: 410,
              child: Column(children: [
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    hintText: '${AppLang.t('playlist_title')} (Opsional)',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: searchCtrl,
                  decoration: InputDecoration(
                    hintText: AppLang.t('search_hint'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: q.isNotEmpty
                        ? IconButton(icon: const Icon(Icons.close_rounded, size: 16), onPressed: () => setDlgState(() { searchCtrl.clear(); q = ''; }))
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onChanged: (v) => setDlgState(() => q = v),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final s = filtered[idx];
                      final maxV = QuranAudioService.surahVerseCounts[s.id - 1];
                      final item = picked[s.id];
                      final isChecked = item != null;
                      final isFull = item?['isFull'] as bool? ?? true;
                      final rep = item?['repeat'] as int? ?? 1;
                      final startV = (item?['start'] as int? ?? 1).clamp(1, maxV);
                      final endV = (item?['end'] as int? ?? maxV).clamp(startV, maxV);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Row(children: [
                            Checkbox(
                              activeColor: brand,
                              visualDensity: VisualDensity.compact,
                              value: isChecked,
                              onChanged: (val) => setDlgState(() {
                                if (val == true) {
                                  picked[s.id] = {'surahId': s.id, 'surahName': s.nameLatin, 'start': 1, 'end': maxV, 'repeat': 1, 'isFull': true};
                                } else {
                                  picked.remove(s.id);
                                }
                              }),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => setDlgState(() {
                                  if (isChecked) {
                                    picked.remove(s.id);
                                  } else {
                                    picked[s.id] = {'surahId': s.id, 'surahName': s.nameLatin, 'start': 1, 'end': maxV, 'repeat': 1, 'isFull': true};
                                  }
                                }),
                                child: Text('${s.id}. ${s.nameLatin}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, fontWeight: isChecked ? FontWeight.bold : FontWeight.w500)),
                              ),
                            ),
                            if (isChecked) ...[
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => setDlgState(() {
                                  final nextFull = !isFull;
                                  item['isFull'] = nextFull;
                                  if (nextFull) { item['start'] = 1; item['end'] = maxV; }
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: isFull ? brand : brand.withOpacity(0.14), borderRadius: BorderRadius.circular(12)),
                                  child: Text(isFull ? 'Full' : '${AppLang.t('verses')}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: isFull ? Colors.white : brand)),
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => setDlgState(() {
                               final cycle = List<int>.of(<int>{1, 2, 3, 5});
                                  final nextIdx = (cycle.indexOf(rep) + 1) % cycle.length;
                                  item['repeat'] = cycle[nextIdx];
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.grey.withOpacity(0.16), borderRadius: BorderRadius.circular(12)),
                                  child: Text('${rep}x', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            ],
                          ]),
                          if (isChecked && !isFull)
                            Padding(
                              padding: const EdgeInsets.only(left: 10, right: 4, bottom: 6, top: 2),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Row(children: [
                                  Text('${AppLang.t('verses')}: ', style: const TextStyle(fontSize: 11.5, color: Colors.grey)),
                                  _buildVerseStepperBox(
                                    value: startV,
                                    min: 1,
                                    max: maxV,
                                    brand: brand,
                                    onChanged: (val) => setDlgState(() {
                                      item['start'] = val;
                                      if ((item['end'] as int) < val) item['end'] = val;
                                    }),
                                  ),
                                  const Padding(padding: EdgeInsets.symmetric(horizontal: 5), child: Text('-', style: TextStyle(fontWeight: FontWeight.bold))),
                                  _buildVerseStepperBox(
                                    value: endV,
                                    min: startV,
                                    max: maxV,
                                    brand: brand,
                                    onChanged: (val) => setDlgState(() => item['end'] = val),
                                  ),
                                  const SizedBox(width: 5),
                                  Text('/$maxV', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                ]),
                              ),
                            ),
                        ]),
                      );
                    },
                  ),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: picked.isEmpty ? null : () async {
                  final orderedKeys = picked.keys.toList()..sort();
                  final segments = orderedKeys.map((k) {
                    final m = picked[k]!;
                    return {'surahId': m['surahId'], 'surahName': m['surahName'], 'start': m['start'], 'end': m['end'], 'repeat': m['repeat']};
                  }).toList();
                  var finalTitle = titleCtrl.text.trim();
                  if (finalTitle.isEmpty) {
                    int num = _customPlaylists.length + 1;
                    while (_customPlaylists.any((p) => (p['title'] as String).toLowerCase() == 'playlist $num')) { num++; }
                    finalTitle = 'Playlist $num';
                  }
                  final updatedPl = {'title': finalTitle, 'subtitle': '${segments.length} Surah', 'segments': segments};
                  final prefs = await SharedPreferences.getInstance();
                  if (editIndex == null) { _customPlaylists.add(updatedPl); } else { _customPlaylists[editIndex] = updatedPl; }
                  await prefs.setStringList('custom_playlists', _customPlaylists.map((e) => jsonEncode(e)).toList());
                  if (ctx.mounted) Navigator.pop(ctx);
                  setState(() {});
                },
                child: Text(picked.isEmpty ? 'Tambahkan' : 'Tambahkan (${picked.length})'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildVerseStepperBox({
    required int value,
    required int min,
    required int max,
    required Color brand,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      height: 30,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: brand.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: value > min ? () => onChanged((value - 1).clamp(min, max)) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.remove_rounded, size: 15, color: value > min ? brand : Colors.grey),
            ),
          ),
          SizedBox(
            width: 38,
            child: TextFormField(
              key: ValueKey('verse_${min}_${max}_$value'),
              initialValue: '$value',
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (txt) {
                final parsed = int.tryParse(txt);
                if (parsed != null && parsed >= min && parsed <= max) {
                  onChanged(parsed);
                }
              },
              onFieldSubmitted: (txt) {
                final parsed = int.tryParse(txt) ?? value;
                onChanged(parsed.clamp(min, max));
              },
            ),
          ),
          InkWell(
            onTap: value < max ? () => onChanged((value + 1).clamp(min, max)) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.add_rounded, size: 15, color: value < max ? brand : Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  void _showPlaylistAudioGearPopup() {
    final audio = QuranAudioService.instance;
    final brand = Theme.of(context).primaryColor;
    int plRep = audio.playlistRepeatTarget.value;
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
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Text('Atur Pengulangan', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Ulangi Keseluruhan', style: TextStyle(fontSize: 13.5)),
              DropdownButton<int>(
                underline: const SizedBox.shrink(),
                value: plRep,
                style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5),
                items: repItems.map((e) => DropdownMenuItem(value: e['val'] as int, child: Text(e['label'] as String))).toList(),
                onChanged: (v) => setDlgState(() => plRep = v ?? 0),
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
                audio.playlistRepeatTarget.value = plRep;
                await audio.setSpeed(speed);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: Text('OK', style: TextStyle(color: brand, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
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
                return InkWell(
                  onTap: () => _openSurahReader(sId, vNum),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('QS. $sName : ${AppLang.t('verses')} $vNum • ${QuranAudioService.instance.selectedReciter.value.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 11.5)),
                  ),
                );
              },
            ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              IconButton(icon: Icon(Icons.settings_rounded, color: primary, size: 22), onPressed: _showPlaylistAudioGearPopup),
              IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: QuranAudioService.instance.skipToPrevious),
              ValueListenableBuilder<bool>(
                valueListenable: QuranAudioService.instance.isPlaying,
                builder: (_, playing, __) => IconButton(iconSize: 34, icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded, color: primary), onPressed: QuranAudioService.instance.togglePlayPause),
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
    final isVisible = QuranAudioService.instance.isPlayerVisible.value;
    final isPlaying = QuranAudioService.instance.isPlaying.value;
    final activeTitle = QuranAudioService.instance.activePlaylistTitle.value;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bannerBg = isDark ? const Color(0xFF1C1C1C) : primary;
    final btnTextCol = isDark ? const Color(0xFF111111) : primary;
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
        child: Container(
          width: double.infinity,
          height: 122,
          decoration: BoxDecoration(
            color: bannerBg,
            borderRadius: BorderRadius.circular(16),
            border: isDark ? Border.all(color: Colors.white12, width: 1) : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(AppLang.t('playlist_sub'), style: const TextStyle(color: Colors.white70, fontSize: 11)),
                          const SizedBox(height: 2),
                          Text(AppLang.t('playlist_title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 2),
                          Text(AppLang.t('playlist_desc'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: () => _openPlaylistEditor(),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                        child: Text(AppLang.t('create_btn'), style: TextStyle(color: btnTextCol, fontSize: 11, fontWeight: FontWeight.bold)),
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
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          itemCount: all.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final pl = all[index];
            final isCustom = index < _customPlaylists.length;
            final isThisActive = isVisible && activeTitle == pl['title'];

            return Material(
              color: isThisActive
                  ? primary.withOpacity(isDark ? 0.24 : 0.08)
                  : (isDark ? Colors.white.withOpacity(0.04) : Colors.white),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _showPlaylistDetailsPopup(pl, isCustom ? index : null),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isThisActive ? primary.withOpacity(0.45) : Colors.grey.withOpacity(0.18),
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: primary.withOpacity(0.14),
                        child: Icon(
                          isCustom ? Icons.playlist_add_check_rounded : Icons.queue_music_rounded,
                          color: isDark ? Colors.white : primary,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pl['title'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14.5,
                                color: isThisActive ? (isDark ? Colors.white : primary) : null,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              pl['subtitle'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      if (isCustom) ...[
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          icon: Icon(Icons.edit_outlined, size: 19, color: Colors.grey[600]),
                          onPressed: () => _openPlaylistEditor(editIndex: index),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          icon: Icon(Icons.delete_outline_rounded, size: 19, color: Colors.grey[600]),
                          onPressed: () => _confirmDeletePlaylist(index, pl['title'] as String),
                        ),
                      ],
                      const SizedBox(width: 4),
                      InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () {
                          if (isThisActive) {
                            QuranAudioService.instance.togglePlayPause();
                          } else {
                            _playPlaylist(pl, startIndex: 0, openReader: true);
                          }
                        },
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: isThisActive ? primary : primary.withOpacity(0.14),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: isThisActive
                              ? _EqualizerBars(isPlaying: isPlaying, color: Colors.white)
                              : Icon(Icons.play_arrow_rounded, color: isDark ? Colors.white : primary, size: 24),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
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
        backgroundColor: primary,
        foregroundColor: Colors.white,
        title: Text(AppLang.t('playlist_title'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [IconButton(icon: const Icon(Icons.add_circle_outline_rounded), onPressed: () => _openPlaylistEditor())],
      ),
      body: _buildContent(primary),
    );
  }
}

class _EqualizerBars extends StatefulWidget {
  final bool isPlaying;
  final Color color;
  const _EqualizerBars({required this.isPlaying, required this.color});

  @override
  State<_EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<_EqualizerBars> with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
    if (widget.isPlaying) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant _EqualizerBars oldWidget) {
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
        final h1 = widget.isPlaying ? 6.0 + 9.0 * ((math.sin(t) + 1) / 2) : 7.0;
        final h2 = widget.isPlaying ? 6.0 + 9.0 * ((math.sin(t + 2.1) + 1) / 2) : 12.0;
        final h3 = widget.isPlaying ? 6.0 + 9.0 * ((math.sin(t + 4.2) + 1) / 2) : 9.0;
        return SizedBox(
          width: 18,
          height: 18,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(width: 3.2, height: h1, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 3.2, height: h2, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
              Container(width: 3.2, height: h3, decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(2))),
            ],
          ),
        );
      },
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

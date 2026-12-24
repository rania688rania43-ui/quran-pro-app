import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/localization/app_lang.dart';
import '../../../core/models/quran_models.dart';
import '../../audio_player/audio_service.dart';
import '../tajwid_settings_page.dart';

class SurahDialogs {
  static const Color _darkGreen = Color(0xFF1E5641);

  static void showJumpTo({
    required BuildContext context,
    required Surah currentSurah,
    required List<Surah> allSurahs,
    required void Function(Surah targetSurah, int targetVerse) onJump,
  }) {
    int selectedSurahId = currentSurah.id;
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
                        DropdownButton<int>(isExpanded: true, value: selectedSurahId, items: allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}'))).toList(), onChanged: (val) => setDlgState(() { selectedSurahId = val ?? 1; selectedVerse = 1; })),
                        DropdownButton<int>(isExpanded: true, value: selectedVerse.clamp(1, maxV), items: List.generate(maxV, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('${AppLang.t('verses')} $v'))).toList(), onChanged: (val) => setDlgState(() => selectedVerse = val ?? 1)),
                      ]),
                      Center(
                        child: DropdownButton<int>(
                          value: 1,
                          items: List.generate(30, (i) => i + 1).map((j) => DropdownMenuItem(value: j, child: Text('${AppLang.t('juz')} $j'))).toList(),
                          onChanged: (juz) { Navigator.pop(ctx); final sId = ((juz ?? 1) * 3).clamp(1, 114); onJump(allSurahs.firstWhere((s) => s.id == sId, orElse: () => currentSurah), 1); },
                        ),
                      ),
                      Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        DropdownButton<int>(isExpanded: true, value: selectedPage, items: List.generate(604, (i) => i + 1).map((p) => DropdownMenuItem(value: p, child: Text('${AppLang.t('page')} $p'))).toList(), onChanged: (p) => setDlgState(() => selectedPage = p ?? 1)),
                        ElevatedButton(onPressed: () { Navigator.pop(ctx); final sId = ((selectedPage / 604) * 114).ceil().clamp(1, 114); onJump(allSurahs.firstWhere((s) => s.id == sId, orElse: () => currentSurah), 1); }, child: const Text('OK')),
                      ]),
                    ]),
                  ),
                ]),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLang.t('cancel'))),
                ElevatedButton(onPressed: () { Navigator.pop(ctx); onJump(allSurahs.firstWhere((s) => s.id == selectedSurahId, orElse: () => currentSurah), selectedVerse); }, child: const Text('OK')),
              ],
            );
          },
        ),
      ),
    );
  }
  static void showAudioGear({
    required BuildContext context,
    required bool fromPlaylist,
    required List<Surah> allSurahs,
  }) {
    final audio = QuranAudioService.instance;
    final brand = Theme.of(context).primaryColor;
    final bool isFromPlaylist = fromPlaylist || audio.activePlaylistTitle.value != null;
    final int activeSurah = audio.currentSurahId.value.clamp(1, 114);
    final int activeVerse = audio.currentVerse.value.clamp(1, QuranAudioService.surahVerseCounts[activeSurah - 1]);
    int fromSurah = audio.isPlayerVisible.value ? activeSurah : audio.rangeStartSurah.value;
    int fromVerse = audio.isPlayerVisible.value
        ? activeVerse
        : audio.rangeStartVerse.value.clamp(1, QuranAudioService.surahVerseCounts[fromSurah - 1]);
    int toSurah = (audio.isPlayerVisible.value && audio.rangeEndSurah.value < fromSurah)
        ? fromSurah
        : audio.rangeEndSurah.value;
    int toVerse = audio.rangeEndVerse.value.clamp(1, QuranAudioService.surahVerseCounts[toSurah - 1]);
    final int initialFromSurah = fromSurah;
    final int initialFromVerse = fromVerse;
    int perAyah = audio.repeatTarget.value;
    int overallRep = isFromPlaylist ? audio.playlistRepeatTarget.value : audio.overallRepeatTarget.value;
    double speed = audio.playbackSpeed.value;
    final double initialSpeed = speed;

    const repItems = [
      {'label': '1 x', 'val': 1}, {'label': '2 x', 'val': 2}, {'label': '3 x', 'val': 3},
      {'label': '4 x', 'val': 4}, {'label': '5 x', 'val': 5}, {'label': '∞', 'val': 0},
    ];
    const speedItems = [
      {'label': 'Lambat', 'val': 0.75}, {'label': 'Agak Lambat', 'val': 0.9},
      {'label': 'Normal', 'val': 1.0}, {'label': 'Agak Cepat', 'val': 1.25}, {'label': 'Cepat', 'val': 1.5},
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
                      Expanded(flex: 3, child: DropdownButton<int>(isExpanded: true, underline: const SizedBox.shrink(), value: fromSurah, style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5), items: allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}', overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) => setDlgState(() { fromSurah = v ?? 1; fromVerse = 1; }))),
                      const SizedBox(width: 8),
                      DropdownButton<int>(underline: const SizedBox.shrink(), value: fromVerse.clamp(1, maxFrom), style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5), items: List.generate(maxFrom, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(), onChanged: (v) => setDlgState(() => fromVerse = v ?? 1)),
                    ]),
                    const SizedBox(height: 6),
                    const Text('Sampai', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                    Row(children: [
                      Expanded(flex: 3, child: DropdownButton<int>(isExpanded: true, underline: const SizedBox.shrink(), value: toSurah, style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5), items: allSurahs.map((s) => DropdownMenuItem(value: s.id, child: Text('${s.id}. ${s.nameLatin}', overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) => setDlgState(() { toSurah = v ?? 114; toVerse = QuranAudioService.surahVerseCounts[toSurah - 1]; }))),
                      const SizedBox(width: 8),
                      DropdownButton<int>(underline: const SizedBox.shrink(), value: toVerse.clamp(1, maxTo), style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5), items: List.generate(maxTo, (i) => i + 1).map((v) => DropdownMenuItem(value: v, child: Text('$v'))).toList(), onChanged: (v) => setDlgState(() => toVerse = v ?? maxTo)),
                    ]),
                    const SizedBox(height: 8),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      const Text('Ulangi Per-ayat', style: TextStyle(fontSize: 13.5)),
                      DropdownButton<int>(underline: const SizedBox.shrink(), value: perAyah, style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5), items: repItems.map((e) => DropdownMenuItem(value: e['val'] as int, child: Text(e['label'] as String))).toList(), onChanged: (v) => setDlgState(() => perAyah = v ?? 1)),
                    ]),
                  ],
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Ulangi Keseluruhan', style: TextStyle(fontSize: 13.5)),
                    DropdownButton<int>(underline: const SizedBox.shrink(), value: overallRep, style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5), items: repItems.map((e) => DropdownMenuItem(value: e['val'] as int, child: Text(e['label'] as String))).toList(), onChanged: (v) => setDlgState(() => overallRep = v ?? 0)),
                  ]),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Kecepatan Suara', style: TextStyle(fontSize: 13.5)),
                    DropdownButton<double>(underline: const SizedBox.shrink(), value: speedItems.any((e) => e['val'] == speed) ? speed : 1.0, style: TextStyle(color: brand, fontWeight: FontWeight.w600, fontSize: 13.5), items: speedItems.map((e) => DropdownMenuItem(value: e['val'] as double, child: Text(e['label'] as String))).toList(), onChanged: (v) async { final nextSpeed = v ?? 1.0; setDlgState(() => speed = nextSpeed); await audio.setSpeed(nextSpeed); }),
                  ]),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () async { await audio.setSpeed(initialSpeed); if (ctx.mounted) Navigator.pop(ctx); }, child: Text(AppLang.t('cancel'), style: TextStyle(color: brand, fontWeight: FontWeight.bold))),
              TextButton(onPressed: () async {
                Navigator.pop(ctx);
                if (isFromPlaylist) {
                  audio.playlistRepeatTarget.value = overallRep;
                  await audio.setSpeed(speed);
                } else {
                  final bool rangeChanged = (fromSurah != initialFromSurah) || (fromVerse != initialFromVerse);
                  await audio.applyRepeatSettings(startSurah: fromSurah, startVerse: fromVerse, endSurah: toSurah, endVerse: toVerse, perAyahRepeat: perAyah, overallRepeat: overallRep, speed: speed, startPlaying: !audio.isPlayerVisible.value || rangeChanged);
                }
              }, child: Text('OK', style: TextStyle(color: brand, fontWeight: FontWeight.bold))),
            ],
          );
        },
      ),
    );
  }
  static void showVerseActions({
    required BuildContext context,
    required Surah currentSurah,
    required Verse verse,
    required bool isBookmarked,
    required void Function(String message) onFeedback,
    required VoidCallback onToggleBookmark,
    required VoidCallback onSaveLastRead,
  }) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text('QS. ${currentSurah.nameLatin} : ${verse.verseNumber}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          const Divider(height: 1),
          ListTile(leading: const Icon(Icons.play_arrow_rounded), title: const Text('Play Audio'), onTap: () { Navigator.pop(context); QuranAudioService.instance.playSurahFromVerse(currentSurah.id, verse.verseNumber); }),
          ListTile(
            leading: const Icon(Icons.copy_rounded),
            title: const Text('Copy'),
            onTap: () {
              Navigator.pop(context);
              Clipboard.setData(ClipboardData(text: '${verse.textUthmani}\n${verse.translationId} (QS. ${currentSurah.nameLatin}: ${verse.verseNumber})'));
              final code = AppLang.currentCode.value;
              final msg = (code == 'id' || code == 'ms')
                  ? 'Ayat berhasil disalin • ${currentSurah.nameLatin} : ${verse.verseNumber}'
                  : (code == 'ar' ? 'تم نسخ الآية • ${currentSurah.nameLatin} : ${verse.verseNumber}' : 'Verse copied • ${currentSurah.nameLatin} : ${verse.verseNumber}');
              onFeedback(msg);
            },
          ),
          ListTile(leading: Icon(isBookmarked ? Icons.bookmark_remove : Icons.bookmark_add_outlined), title: Text(AppLang.t('tab_bookmark')), onTap: () { Navigator.pop(context); onToggleBookmark(); }),
          ListTile(leading: const Icon(Icons.push_pin_outlined), title: Text(AppLang.t('last_read')), onTap: () { Navigator.pop(context); onSaveLastRead(); }),
        ]),
      ),
    );
  }
  static void showReadingSettings({
    required BuildContext context,
    required double arabicFontSize,
    required String rasmType,
    required bool tajwidEnabled,
    required bool showLatin,
    required bool showTranslation,
    required bool isPageMode,
    required ValueChanged<double> onFontSizeChanged,
    required ValueChanged<String> onRasmChanged,
    required ValueChanged<bool> onTajwidChanged,
    required ValueChanged<bool> onLatinChanged,
    required ValueChanged<bool> onTranslationChanged,
    required VoidCallback onReciterOrGuideUpdated,
  }) {
    double curSize = arabicFontSize;
    String curRasm = rasmType;
    bool curTajwid = tajwidEnabled;
    bool curLatin = showLatin;
    bool curTrans = showTranslation;

    Future<void> updateFont(double newVal, StateSetter setModalState) async {
      final clamped = newVal.clamp(20.0, 42.0);
      setModalState(() => curSize = clamped);
      onFontSizeChanged(clamped);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('arabic_font_size', clamped);
    }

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
                  IconButton(icon: const Icon(Icons.chevron_left_rounded), onPressed: () => updateFont(curSize - 2, setModalState)),
                  Expanded(child: Slider(value: curSize, min: 20, max: 42, divisions: 11, onChanged: (val) => updateFont(val, setModalState))),
                  Text('${curSize.round()}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  IconButton(icon: const Icon(Icons.chevron_right_rounded), onPressed: () => updateFont(curSize + 2, setModalState)),
                ]),
                const SizedBox(height: 8),
                Text(AppLang.t('rasm_type'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  value: curRasm,
                  decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                  items: const [DropdownMenuItem(value: 'indopak', child: Text('IndoPak')), DropdownMenuItem(value: 'uthmani', child: Text('Utsmani (Madinah)'))],
                  onChanged: (v) async { if (v != null) { setModalState(() => curRasm = v); onRasmChanged(v); final prefs = await SharedPreferences.getInstance(); await prefs.setString('rasm_type', v); } },
                ),
                const SizedBox(height: 12),
                Text(AppLang.t('reciter'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  value: QuranAudioService.instance.selectedReciter.value.id,
                  isExpanded: true,
                  decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                  items: QuranAudioService.reciters.map((r) => DropdownMenuItem(value: r.id, child: Text(r.name, overflow: TextOverflow.ellipsis))).toList(),
                  onChanged: (id) async { final rec = QuranAudioService.reciters.firstWhere((r) => r.id == id); await QuranAudioService.instance.setReciter(rec); setModalState(() {}); onReciterOrGuideUpdated(); },
                ),
                const SizedBox(height: 6),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(AppLang.t('tajwid_color'), style: const TextStyle(fontSize: 13.5)), value: curTajwid, onChanged: (val) async { setModalState(() => curTajwid = val); onTajwidChanged(val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('tajwid_enabled', val); }),
                ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.color_lens_outlined), title: Text(AppLang.t('tajwid_guide'), style: const TextStyle(fontSize: 13)), trailing: const Icon(Icons.chevron_right), onTap: () { Navigator.pop(context); Navigator.push(context, MaterialPageRoute(builder: (_) => const TajwidSettingsPage())).then((_) => onReciterOrGuideUpdated()); }),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(AppLang.t('show_latin'), style: TextStyle(fontSize: 13.5, color: isPageMode ? Colors.grey : null)), subtitle: isPageMode ? const Text('Nonaktif saat di Mode Mushaf', style: TextStyle(fontSize: 11, color: Colors.grey)) : null, value: curLatin, onChanged: isPageMode ? null : (val) async { setModalState(() => curLatin = val); onLatinChanged(val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('show_latin', val); }),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(AppLang.t('show_translation'), style: TextStyle(fontSize: 13.5, color: isPageMode ? Colors.grey : null)), subtitle: isPageMode ? const Text('Nonaktif saat di Mode Mushaf', style: TextStyle(fontSize: 11, color: Colors.grey)) : null, value: curTrans, onChanged: isPageMode ? null : (val) async { setModalState(() => curTrans = val); onTranslationChanged(val); final prefs = await SharedPreferences.getInstance(); await prefs.setBool('show_translation', val); }),
              ]),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(AppLang.t('close')))],
        ),
      ),
    );
  }
}

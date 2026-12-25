import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../../core/utils/tajwid_helper.dart';
import '../audio_player/audio_service.dart';

class TajwidSettingsPage extends StatefulWidget {
  const TajwidSettingsPage({super.key});

  @override
  State<TajwidSettingsPage> createState() => _TajwidSettingsPageState();
}

class _TajwidSettingsPageState extends State<TajwidSettingsPage> {
  final AudioPlayer _samplePlayer = AudioPlayer();
  StreamSubscription<void>? _completeSub;
  String? _playingKey;

  static const List<Map<String, dynamic>> _rules = [
    {
      'key': 'ghunnah',
      'title': 'Ghunnah',
      'color': Color(0xFFE68A00),
      'desc': 'Nun bertasydid (نّ) atau Mim bertasydid (مّ). Dibaca mendengung dan ditahan 2 harakat.',
      'parts': ['اِ', 'نَّ', ' الَّذِيْنَ اٰمَنُوْا وَعَمِلُوا الصّٰلِحٰتِ'],
      'ref': '(QS. Al-Bayyinah: 7)',
      'globalAyah': 6137,
    },
    {
      'key': 'idgham_ghunnah',
      'title': 'Idgham Bighunnah',
      'color': Color(0xFF8E24AA),
      'desc': 'Nun mati atau tanwin bertemu huruf ي ن م و. Dilebur dengan dengung 2 harakat.',
      'parts': ['وَجَعَلْنَا سِرَا', 'جًا وَّ', 'هَّاجًا'],
      'ref': '(QS. An-Naba\': 13)',
      'globalAyah': 5685,
    },
    {
      'key': 'idgham_wo_ghunnah',
      'title': 'Idgham Bilaghunnah',
      'color': Color(0xFF616161),
      'desc': 'Nun mati atau tanwin bertemu huruf Lam (ل) atau Ra (ر). Dilebur tanpa dengung.',
      'parts': ['فَهُوَ فِيْ عِيْشَ', 'ةٍ رَّ', 'اضِيَةٍ'],
      'ref': '(QS. Al-Qari\'ah: 7)',
      'globalAyah': 6164,
    },
    {
      'key': 'idgham_shafawi',
      'title': 'Idgham Mitslain (Mimi)',
      'color': Color(0xFF8BC34A),
      'desc': 'Mim mati (مْ / م) bertemu huruf Mim berharakat (م). Dilebur disertai dengung 2 harakat.',
      'parts': ['الَّذِيْٓ اَطْعَمَهُ', 'مْ مِّ', 'نْ جُوْعٍ'],
      'ref': '(QS. Quraisy: 4)',
      'globalAyah': 6197,
    },
    {
      'key': 'iqlab',
      'title': 'Iqlab',
      'color': Color(0xFF0288D1),
      'desc': 'Nun mati atau tanwin bertemu huruf Ba (ب). Bunyi N ditukar menjadi Mim disertai dengung 2 harakat.',
      'parts': ['كَلَّا لَيُ', 'نْۢبَ', 'ذَنَّ فِى الْحُطَمَةِ'],
      'ref': '(QS. Al-Humazah: 4)',
      'globalAyah': 6183,
    },
    {
      'key': 'ikhfa',
      'title': 'Ikhfa',
      'color': Color(0xFFE53935),
      'desc': 'Nun mati atau tanwin bertemu salah satu dari 15 huruf Ikhfa. Dibaca samar mendengung 2 harakat.',
      'parts': ['مِ', 'نْ شَ', 'رِّ مَا خَلَقَ'],
      'ref': '(QS. Al-Falaq: 2)',
      'globalAyah': 6227,
    },
    {
      'key': 'ikhfa_shafawi',
      'title': 'Ikhfa Syafawi',
      'color': Color(0xFFEC407A),
      'desc': 'Mim mati (مْ / م) bertemu huruf Ba (ب). Dibaca samar di bibir dengan dengung 2 harakat.',
      'parts': ['تَرْمِيْهِ', 'مْ بِ', 'حِجَارَةٍ مِّنْ سِجِّيْلٍ'],
      'ref': '(QS. Al-Fil: 4)',
      'globalAyah': 6192,
    },
    {
      'key': 'qalqalah',
      'title': 'Qalqalah',
      'color': Color(0xFF2E7D32),
      'desc': 'Huruf ق ط ب ج د berharakat sukun atau mati karena waqaf. Dibaca memantul jelas.',
      'parts': ['قُلْ هُوَ اللّٰهُ اَحَ', 'دٌ', ''],
      'ref': '(QS. Al-Ikhlas: 1)',
      'globalAyah': 6222,
    },
  ];
  @override
  void initState() {
    super.initState();
    TajwidHelper.loadRulePrefs().then((_) {
      if (mounted) setState(() {});
    });
    _completeSub = _samplePlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingKey = null);
    });
  }

  Future<void> _playSample(String key, int globalAyah) async {
    if (_playingKey == key) {
      await _samplePlayer.stop();
      if (mounted) setState(() => _playingKey = null);
      return;
    }
    if (QuranAudioService.instance.isPlaying.value) {
      await QuranAudioService.instance.togglePlayPause();
    }
    await _samplePlayer.stop();
    if (mounted) setState(() => _playingKey = key);
    final dot = String.fromCharCode(46);
    final host = 'cdn${dot}islamic${dot}network';
    try {
      await _samplePlayer.play(UrlSource('https://$host/quran/audio/128/ar.alafasy/$globalAyah.mp3'));
    } catch (_) {
      if (mounted) setState(() => _playingKey = null);
    }
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    _samplePlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final normalColor = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF1F1A17);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan & Panduan Tajwid')),
      body: ListView.builder(
        padding: const EdgeInsets.all(14),
        itemCount: _rules.length,
        itemBuilder: (context, index) {
          final item = _rules[index];
          final key = item['key'] as String;
          final color = TajwidHelper.ruleColors[key] ?? (item['color'] as Color);
          final parts = item['parts'] as List<String>;
          final isOn = TajwidHelper.activeRules[key] ?? true;
          final isPlaying = _playingKey == key;

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: color,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(item['title'], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15))),
                      Switch(
                        value: isOn,
                        activeColor: Colors.white,
                        activeTrackColor: Colors.black26,
                        onChanged: (val) async {
                          await TajwidHelper.setRuleEnabled(key, val);
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(item['desc'], style: const TextStyle(fontSize: 13, height: 1.45)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(isPlaying ? Icons.stop_circle_rounded : Icons.volume_up_rounded, color: color),
                            tooltip: 'Dengarkan Contoh Ayat',
                            onPressed: () => _playSample(key, item['globalAyah'] as int),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                RichText(
                                  textAlign: TextAlign.right,
                                  textDirection: TextDirection.rtl,
                                  text: TextSpan(
                                    style: TextStyle(fontFamily: 'LPMQ', fontSize: 21, height: 1.7, fontWeight: FontWeight.w500, color: normalColor),
                                    children: List.generate(parts.length, (i) => TextSpan(
                                      text: parts[i],
                                      style: (i.isOdd && isOn) ? TextStyle(color: color, fontWeight: FontWeight.w700) : null,
                                    )),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(item['ref'], style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

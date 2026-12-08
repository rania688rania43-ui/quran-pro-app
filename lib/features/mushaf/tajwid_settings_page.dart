import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../../core/utils/tajwid_helper.dart';

class TajwidSettingsPage extends StatefulWidget {
  const TajwidSettingsPage({super.key});

  @override
  State<TajwidSettingsPage> createState() => _TajwidSettingsPageState();
}

class _TajwidSettingsPageState extends State<TajwidSettingsPage> {
  final AudioPlayer _samplePlayer = AudioPlayer();
  String? _playingKey;

  static const List<Map<String, dynamic>> _rules = [
    {
      'key': 'ghunnah',
      'title': 'Ghunnah',
      'color': Color(0xFFD97724),
      'desc': 'Nun bertasydid (نّ) atau Mim bertasydid (مّ). Dibaca mendengung dan ditahan 2 harakat.',
      'parts': ['ثُ', 'مَّ', ' لَتَرَوُ', 'نَّ', 'هَا عَيْنَ الْيَقِيْنِ'],
      'ref': '(QS. At-Takatsur: 7)',
      'globalAyah': 6175,
    },
    {
      'key': 'idgham_ghunnah',
      'title': 'Idgham Bighunnah',
      'color': Color(0xFF9C27B0),
      'desc': 'Nun mati atau tanwin bertemu huruf ي ن م و. Dilebur dengan dengung 2 harakat.',
      'parts': ['فَمَ', 'نْ يَّ', 'عْمَلْ مِثْقَالَ ذَرَّةٍ خَيْ', 'رًا يَّ', 'رَهٗ'],
      'ref': '(QS. Az-Zalzalah: 7)',
      'globalAyah': 6145,
    },
    {
      'key': 'idgham_wo_ghunnah',
      'title': 'Idgham Bilaghunnah',
      'color': Color(0xFF757575),
      'desc': 'Nun mati atau tanwin bertemu huruf Lam (ل) atau Ra (ر). Dilebur tanpa dengung.',
      'parts': ['وَيْ', 'لٌ لِّ', 'كُلِّ هُمَزَ', 'ةٍ لُّ', 'مَزَةٍ'],
      'ref': '(QS. Al-Humazah: 1)',
      'globalAyah': 6180,
    },
    {
      'key': 'idgham_shafawi',
      'title': 'Idgham Mitslain (Mimi)',
      'color': Color(0xFF7CB342),
      'desc': 'Mim mati (مْ) bertemu huruf Mim berharakat (م). Dilebur disertai dengung 2 harakat.',
      'parts': ['رَانَ عَلٰى قُلُوْبِهِ', 'مْ مَّ', 'ا كَانُوْا يَكْسِبُوْنَ'],
      'ref': '(QS. Al-Muthaffifin: 14)',
      'globalAyah': 5862,
    },
    {
      'key': 'iqlab',
      'title': 'Iqlab',
      'color': Color(0xFF039BE5),
      'desc': 'Nun mati atau tanwin bertemu huruf Ba (ب). Bunyi N ditukar menjadi Mim disertai dengung 2 harakat.',
      'parts': ['اَلِيْ', 'مٌۢ بِ', 'مَا كَانُوْا يَكْذِبُوْنَ'],
      'ref': '(QS. Al-Baqarah: 10)',
      'globalAyah': 17,
    },
    {
      'key': 'ikhfa',
      'title': 'Ikhfa',
      'color': Color(0xFFE53935),
      'desc': 'Nun mati atau tanwin bertemu salah satu dari 15 huruf Ikhfa. Dibaca samar mendengung 2 harakat.',
      'parts': ['وَكُ', 'نْتُ', 'مْ اَمْوَا', 'تًا فَ', 'اَحْيَاكُمْ'],
      'ref': '(QS. Al-Baqarah: 28)',
      'globalAyah': 35,
    },
    {
      'key': 'ikhfa_shafawi',
      'title': 'Ikhfa Syafawi',
      'color': Color(0xFFEC407A),
      'desc': 'Mim mati (مْ) bertemu huruf Ba (ب). Dibaca samar di bibir dengan dengung 2 harakat.',
      'parts': ['لَسْتَ عَلَيْهِ', 'مْ بِ', 'مُصَيْطِرٍ'],
      'ref': '(QS. Al-Ghasyiyah: 22)',
      'globalAyah': 5989,
    },
    {
      'key': 'qalqalah',
      'title': 'Qalqalah',
      'color': Color(0xFF2E7D32),
      'desc': 'Huruf ق ط ب ج د berharakat sukun atau mati karena waqaf. Dibaca memantul jelas.',
      'parts': ['اِ', 'قْ', 'رَأْ بِاسْمِ رَبِّكَ الَّذِيْ خَلَ', 'قَ', ''],
      'ref': '(QS. Al-\'Alaq: 1)',
      'globalAyah': 6107,
    },
    {
      'key': 'mad_thabii',
      'title': 'Mad Thabi\'i & Mad Jaiz (2–5 Harakat)',
      'color': Color(0xFF5E35B1),
      'desc': 'Bacaan panjang 2 harakat (Mad Asli) atau 2, 4, hingga 5 harakat saat bertemu Hamzah di lain kata (Mad Jaiz Munfashil).',
      'parts': ['وَمَ', 'آ', ' اُنْزِلَ مِنْ قَبْلِكَ'],
      'ref': '(QS. Al-Baqarah: 4)',
      'globalAyah': 11,
    },
    {
      'key': 'mad_wajib',
      'title': 'Mad Wajib & Mad Lazim (4–6 Harakat)',
      'color': Color(0xFFB71C1C),
      'desc': 'Bacaan panjang wajib 4–5 harakat dalam satu kata (Mad Wajib Muttashil) atau 6 harakat penuh (Mad Lazim).',
      'parts': ['وَلَا الضَّ', 'آلِّ', 'يْنَ'],
      'ref': '(QS. Al-Fatihah: 7)',
      'globalAyah': 7,
    },
  ];
  @override
  void initState() {
    super.initState();
    TajwidHelper.loadRulePrefs().then((_) {
      if (mounted) setState(() {});
    });
    _samplePlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingKey = null);
    });
  }

  Future<void> _playSample(String key, int globalAyah) async {
    if (_playingKey == key) {
      await _samplePlayer.stop();
      setState(() => _playingKey = null);
      return;
    }
    await _samplePlayer.stop();
    setState(() => _playingKey = key);
    final dot = String.fromCharCode(46);
    final host = 'cdn${dot}islamic${dot}network';
    await _samplePlayer.play(UrlSource('https://$host/quran/audio/128/ar.alafasy/$globalAyah.mp3'));
  }

  @override
  void dispose() {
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
                          setState(() {});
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
                                    style: TextStyle(fontFamily: 'LPMQ', fontSize: 21, fontWeight: FontWeight.w500, color: normalColor),
                                    children: List.generate(parts.length, (i) => TextSpan(
                                      text: parts[i],
                                      style: i.isOdd ? TextStyle(color: color, fontWeight: FontWeight.w700) : null,
                                    )),
                                  ),
                                ),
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

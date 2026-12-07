import 'package:flutter/material.dart';

class DoaDzikirPage extends StatefulWidget {
  const DoaDzikirPage({super.key});

  @override
  State<DoaDzikirPage> createState() => _DoaDzikirPageState();
}

class _DoaDzikirPageState extends State<DoaDzikirPage> {
  int _tasbihCount = 0;

  static const List<Map<String, String>> _items = [
    {
      'cat': 'Doa Khatam Al-Qur\'an',
      'title': 'Doa Setelah Membaca / Khatam Al-Qur\'an',
      'arabic': 'اَللّٰهُمَّ ارْحَمْنِيْ بِالْقُرْاٰنِ وَاجْعَلْهُ لِيْ اِمَامًا وَّنُوْرًا وَّهُدًى وَّرَحْمَةً',
      'latin': 'Allahummarhamni bil-Qur\'an, waj\'alhu li imaman wa nuran wa hudan wa rahmah.',
      'meaning': 'Ya Allah, rahmatilah aku dengan Al-Qur\'an, jadikanlah ia bagiku pemimpin, cahaya, petunjuk, dan rahmat.',
    },
    {
      'cat': 'Dzikir Pagi & Petang',
      'title': 'Sayyidul Istighfar (Penghulu Istighfar)',
      'arabic': 'اَللّٰهُمَّ اَنْتَ رَبِّيْ لَا اِلٰهَ اِلَّا اَنْتَ خَلَقْتَنِيْ وَاَنَا عَبْدُكَ',
      'latin': 'Allahumma anta rabbi la ilaha illa anta khalaqtani wa ana \'abduka...',
      'meaning': 'Ya Allah, Engkau adalah Tuhanku, tidak ada Tuhan selain Engkau. Engkau telah menciptakanku dan aku adalah hamba-Mu.',
    },
    {
      'cat': 'Dzikir Pagi & Petang',
      'title': 'Dzikir Perlindungan Pagi & Sore (3x)',
      'arabic': 'بِسْمِ اللّٰهِ الَّذِيْ لَا يَضُرُّ مَعَ اسْمِهٖ شَيْءٌ فِى الْاَرْضِ وَلَا فِى السَّمَاۤءِ وَهُوَ السَّمِيْعُ الْعَلِيْمُ',
      'latin': 'Bismillahil-ladzi la yadhurru ma\'asmihi syai\'un fil-ardhi wa la fis-sama\'i wa huwas-sami\'ul-\'alim.',
      'meaning': 'Dengan nama Allah yang tidak ada sesuatu pun di bumi maupun di langit dapat membahayakan bersama nama-Nya, dan Dia Maha Mendengar lagi Maha Mengetahui.',
    },
    {
      'cat': 'Doa Harian',
      'title': 'Doa Sapu Jagat (Kebaikan Dunia & Akhirat)',
      'arabic': 'رَبَّنَآ اٰتِنَا فِى الدُّنْيَا حَسَنَةً وَّفِى الْاٰخِرَةِ حَسَنَةً وَّقِنَا عَذَابَ النَّارِ',
      'latin': 'Rabbana atina fid-dunya hasanatan wa fil-akhirati hasanatan wa qina \'adzaban-nar.',
      'meaning': 'Ya Tuhan kami, berilah kami kebaikan di dunia dan kebaikan di akhirat, dan lindungilah kami dari azab neraka.',
    },
    {
      'cat': 'Doa Harian',
      'title': 'Doa Untuk Kedua Orang Tua',
      'arabic': 'رَبِّ اغْفِرْ لِيْ وَلِوَالِدَيَّ وَارْحَمْهُمَا كَمَا رَبَّيَانِيْ صَغِيْرًا',
      'latin': 'Rabbighfir li wa liwalidayya warhamhuma kama rabbayani shaghira.',
      'meaning': 'Ya Tuhanku, ampunilah dosaku dan dosa kedua orang tuaku, sayangilah keduanya sebagaimana mereka menyayangiku di waktu kecil.',
    },
    {
      'cat': 'Doa Harian',
      'title': 'Doa Sebelum Tidur',
      'arabic': 'بِاسْمِكَ اللّٰهُمَّ اَحْيَا وَاَمُوْتُ',
      'latin': 'Bismikallahumma ahya wa amut.',
      'meaning': 'Dengan nama-Mu ya Allah aku hidup dan dengan nama-Mu aku mati.',
    },
  ];

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E5641),
        foregroundColor: Colors.white,
        title: const Text('Doa & Dzikir Harian', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF1E5641), Color(0xFF2E7D5B)]), borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Tasbih Digital Ringan', style: TextStyle(color: Colors.white70, fontSize: 12)),
                Text('$_tasbihCount / 33', style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
              ])),
              IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white70), onPressed: () => setState(() => _tasbihCount = 0)),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF1E5641), shape: const CircleBorder(), padding: const EdgeInsets.all(18)),
                onPressed: () => setState(() => _tasbihCount++),
                child: const Text('+1', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
            ]),
          ),
          const SizedBox(height: 14),
          ..._items.map((item) => Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(item['cat']!.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primary)),
                const SizedBox(height: 4),
                Text(item['title']!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const Divider(height: 18),
                Text(item['arabic']!, textAlign: TextAlign.right, textDirection: TextDirection.rtl, style: const TextStyle(fontFamily: 'LPMQ', fontSize: 24, height: 2.0)),
                const SizedBox(height: 8),
                Text(item['latin']!, style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: primary)),
                const SizedBox(height: 6),
                Text(item['meaning']!, style: const TextStyle(fontSize: 13.5, height: 1.45)),
              ]),
            ),
          )),
        ],
      ),
    );
  }
}

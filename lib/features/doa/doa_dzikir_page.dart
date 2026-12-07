import 'package:flutter/material.dart';

class DoaDzikirPage extends StatefulWidget {
  const DoaDzikirPage({super.key});

  @override
  State<DoaDzikirPage> createState() => _DoaDzikirPageState();
}

class _DoaDzikirPageState extends State<DoaDzikirPage> {
  int _tasbihCount = 0;
  String _selectedCat = 'Semua';
  String _query = '';

  static const List<String> _categories = [
    'Semua',
    'Doa Para Nabi',
    'Doa Khatam',
    'Dzikir Pagi & Petang',
    'Doa Harian',
  ];

  static const List<Map<String, String>> _items = [
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Ayub AS (Mohon Kesembuhan Penyakit)',
      'source': 'QS. Al-Anbiya\' : 83',
      'arabic': 'اَنِّيْ مَسَّنِيَ الضُّرُّ وَاَنْتَ اَرْحَمُ الرّٰحِمِيْنَ',
      'latin': 'Anni massaniyadh-dhurru wa anta arhamur-rahimin.',
      'meaning': '(Ya Tuhanku), sesungguhnya aku telah ditimpa penyakit dan Engkau adalah Tuhan Yang Maha Penyayang di antara semua penyayang.',
    },
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Yunus AS (Saat Menghadapi Kesulitan Berat)',
      'source': 'QS. Al-Anbiya\' : 87',
      'arabic': 'لَآ اِلٰهَ اِلَّآ اَنْتَ سُبْحٰنَكَ اِنِّيْ كُنْتُ مِنَ الظّٰلِمِيْنَ',
      'latin': 'La ilaha illa anta subhanaka inni kuntu minazh-zhalimin.',
      'meaning': 'Tidak ada Tuhan selain Engkau. Maha Suci Engkau, sesungguhnya aku adalah termasuk orang-orang yang zalim.',
    },
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Musa AS (Lapang Dada & Dimudahkan Urusan)',
      'source': 'QS. Taha : 25-28',
      'arabic': 'رَبِّ اشْرَحْ لِيْ صَدْرِيْ ۙ وَيَسِّرْ لِيْٓ اَمْرِيْ ۙ وَاحْلُلْ عُقْدَةً مِّنْ لِّسَانِيْ ۙ يَفْقَهُوْا قَوْلِيْ',
      'latin': 'Rabbisyrah li shadri, wa yassir li amri, wahlul \'uqdatam-mil-lisani, yafqahu qauli.',
      'meaning': 'Ya Tuhanku, lapangkanlah untukku dadaku, dan mudahkanlah untukku urusanku, dan lepaskanlah kekakuan dari lidahku, supaya mereka mengerti perkataanku.',
    },
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Ibrahim AS (Penegak Sholat & Keluarga Sholeh)',
      'source': 'QS. Ibrahim : 40-41',
      'arabic': 'رَبِّ اجْعَلْنِيْ مُقِيْمَ الصَّلٰوةِ وَمِنْ ذُرِّيَّتِيْۖ رَبَّنَا وَتَقَبَّلْ دُعَاۤءِ ۝ رَبَّنَا اغْفِرْ لِيْ وَلِوَالِدَيَّ وَلِلْمُؤْمِنِيْنَ يَوْمَ يَقُوْمُ الْحِسَابُ',
      'latin': 'Rabbij\'alni muqimash-shalati wa min dzurriyyati, rabbana wa taqabbal du\'a. Rabbanaghfir li wa liwalidayya wa lil-mu\'minina yauma yaqumul-hisab.',
      'meaning': 'Ya Tuhanku, jadikanlah aku dan anak cucuku orang-orang yang tetap mendirikan sholat, ya Tuhan kami perkenankanlah doaku. Ya Tuhan kami, beri ampunlah aku dan kedua ibu bapakku dan sekalian orang mukmin pada hari terjadinya hisab.',
    },
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Sulaiman AS (Syukur Nikmat & Amal Sholeh)',
      'source': 'QS. An-Naml : 19',
      'arabic': 'رَبِّ اَوْزِعْنِيْٓ اَنْ اَشْكُرَ نِعْمَتَكَ الَّتِيْٓ اَنْعَمْتَ عَلَيَّ وَعَلٰى وَالِدَيَّ وَاَنْ اَعْمَلَ صَالِحًا تَرْضٰىهُ',
      'latin': 'Rabbi auzi\'ni an asykura ni\'matakal-lati an\'amta \'alayya wa \'ala walidayya wa an a\'mala shalihan tardhah.',
      'meaning': 'Ya Tuhanku berilah aku ilham untuk tetap mensyukuri nikmat-Mu yang telah Engkau anugerahkan kepadaku dan kepada dua orang ibu bapakku dan untuk mengerjakan amal saleh yang Engkau ridhai.',
    },
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Adam AS (Mohon Ampunan & Rahmat)',
      'source': 'QS. Al-A\'raf : 23',
      'arabic': 'رَبَّنَا ظَلَمْنَآ اَنْفُسَنَا وَاِنْ لَّمْ تَغْفِرْ لَنَا وَتَرْحَمْنَا لَنَكُوْنَنَّ مِنَ الْخٰسِرِيْنَ',
      'latin': 'Rabbana zhalamna anfusana wa il-lam taghfir lana wa tarhamna lanakunanna minal-khasirin.',
      'meaning': 'Ya Tuhan kami, kami telah menganiaya diri kami sendiri, dan jika Engkau tidak mengampuni kami dan memberi rahmat kepada kami, niscaya pastilah kami termasuk orang-orang yang merugi.',
    },
  ];
  static const List<Map<String, String>> _moreItems = [
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Zakariya AS (Mohon Keturunan yang Baik)',
      'source': 'QS. Ali \'Imran : 38',
      'arabic': 'رَبِّ هَبْ لِيْ مِنْ لَّدُنْكَ ذُرِّيَّةً طَيِّبَةً ۚ اِنَّكَ سَمِيْعُ الدُّعَاۤءِ',
      'latin': 'Rabbi hab li mil-ladunka dzurriyyatan thayyibah, innaka sami\'ud-du\'a.',
      'meaning': 'Ya Tuhanku, berilah aku dari sisi Engkau seorang anak yang baik. Sesungguhnya Engkau Maha Pendengar doa.',
    },
    {
      'cat': 'Doa Para Nabi',
      'title': 'Doa Nabi Yusuf AS (Wafat dalam Islam & Bersama Orang Sholeh)',
      'source': 'QS. Yusuf : 101',
      'arabic': 'تَوَفَّنِيْ مُسْلِمًا وَّاَلْحِقْنِيْ بِالصّٰلِحِيْنَ',
      'latin': 'Tawaffani muslimaw-wa alhiqni bish-shalihin.',
      'meaning': 'Wafatkanlah aku dalam keadaan Islam dan gabungkanlah aku dengan orang-orang yang saleh.',
    },
    {
      'cat': 'Doa Khatam',
      'title': 'Doa Setelah Membaca / Khatam Al-Qur\'an',
      'source': 'Doa Khatamul Qur\'an',
      'arabic': 'اَللّٰهُمَّ ارْحَمْنِيْ بِالْقُرْاٰنِ وَاجْعَلْهُ لِيْ اِمَامًا وَّنُوْرًا وَّهُدًى وَّرَحْمَةً',
      'latin': 'Allahummarhamni bil-Qur\'an, waj\'alhu li imaman wa nuran wa hudan wa rahmah.',
      'meaning': 'Ya Allah, rahmatilah aku dengan Al-Qur\'an, jadikanlah ia bagiku pemimpin, cahaya, petunjuk, dan rahmat.',
    },
    {
      'cat': 'Dzikir Pagi & Petang',
      'title': 'Sayyidul Istighfar (Penghulu Istighfar)',
      'source': 'HR. Bukhari',
      'arabic': 'اَللّٰهُمَّ اَنْتَ رَبِّيْ لَا اِلٰهَ اِلَّا اَنْتَ خَلَقْتَنِيْ وَاَنَا عَبْدُكَ وَاَنَا عَلٰى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ',
      'latin': 'Allahumma anta rabbi la ilaha illa anta khalaqtani wa ana \'abduka wa ana \'ala \'ahdika wa wa\'dika mastatha\'tu.',
      'meaning': 'Ya Allah, Engkau adalah Tuhanku, tidak ada Tuhan selain Engkau. Engkau telah menciptakanku dan aku adalah hamba-Mu, dan aku berada di atas perjanjian-Mu semampuku.',
    },
    {
      'cat': 'Dzikir Pagi & Petang',
      'title': 'Dzikir Perlindungan Pagi & Sore (3x)',
      'source': 'HR. Abu Dawud & Tirmidzi',
      'arabic': 'بِسْمِ اللّٰهِ الَّذِيْ لَا يَضُرُّ مَعَ اسْمِهٖ شَيْءٌ فِى الْاَرْضِ وَلَا فِى السَّمَاۤءِ وَهُوَ السَّمِيْعُ الْعَلِيْمُ',
      'latin': 'Bismillahil-ladzi la yadhurru ma\'asmihi syai\'un fil-ardhi wa la fis-sama\'i wa huwas-sami\'ul-\'alim.',
      'meaning': 'Dengan nama Allah yang tidak ada sesuatu pun di bumi maupun di langit dapat membahayakan bersama nama-Nya, dan Dia Maha Mendengar lagi Maha Mengetahui.',
    },
    {
      'cat': 'Doa Harian',
      'title': 'Doa Sapu Jagat (Kebaikan Dunia & Akhirat)',
      'source': 'QS. Al-Baqarah : 201',
      'arabic': 'رَبَّنَآ اٰتِنَا فِى الدُّنْيَا حَسَنَةً وَّفِى الْاٰخِرَةِ حَسَنَةً وَّقِنَا عَذَابَ النَّارِ',
      'latin': 'Rabbana atina fid-dunya hasanatan wa fil-akhirati hasanatan wa qina \'adzaban-nar.',
      'meaning': 'Ya Tuhan kami, berilah kami kebaikan di dunia dan kebaikan di akhirat, dan lindungilah kami dari azab neraka.',
    },
    {
      'cat': 'Doa Harian',
      'title': 'Doa Memohon Pasangan & Keturunan Penyejuk Hati',
      'source': 'QS. Al-Furqan : 74',
      'arabic': 'رَبَّنَا هَبْ لَنَا مِنْ اَزْوَاجِنَا وَذُرِّيّٰتِنَا قُرَّةَ اَعْيُنٍ وَّاجْعَلْنَا لِلْمُتَّقِيْنَ اِمَامًا',
      'latin': 'Rabbana hab lana min azwajina wa dzurriyyatina qurrata a\'yuniw-waj\'alna lil-muttaqina imama.',
      'meaning': 'Ya Tuhan kami, anugerahkanlah kepada kami pasangan kami dan keturunan kami sebagai penyenang hati (kami), dan jadikanlah kami pemimpin bagi orang-orang yang bertakwa.',
    },
    {
      'cat': 'Doa Harian',
      'title': 'Doa Mohon Ilmu Bermanfaat & Rezeki Halal',
      'source': 'HR. Ibnu Majah',
      'arabic': 'اَللّٰهُمَّ اِنِّيْ اَسْأَلُكَ عِلْمًا نَافِعًا وَّرِزْقًا طَيِّبًا وَّعَمَلًا مُتَقَبَّلًا',
      'latin': 'Allahumma inni as\'aluka \'ilman nafi\'an wa rizqan thayyiban wa \'amalan mutaqabbala.',
      'meaning': 'Ya Allah, sesungguhnya aku memohon kepada-Mu ilmu yang bermanfaat, rezeki yang baik (halal), dan amal yang diterima.',
    },
  ];
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final combined = [..._items, ..._moreItems];
    final filtered = combined.where((item) {
      final matchCat = _selectedCat == 'Semua' || item['cat'] == _selectedCat;
      final matchQ = _query.isEmpty ||
          item['title']!.toLowerCase().contains(_query.toLowerCase()) ||
          item['meaning']!.toLowerCase().contains(_query.toLowerCase()) ||
          item['source']!.toLowerCase().contains(_query.toLowerCase());
      return matchCat && matchQ;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E5641),
        foregroundColor: Colors.white,
        title: const Text('Doa Para Nabi & Dzikir', style: TextStyle(fontWeight: FontWeight.bold)),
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
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(hintText: 'Cari doa (mis. Ayub, Yunus, rezeki, sembuh)...', prefixIcon: Icon(Icons.search), isDense: true, border: OutlineInputBorder()),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _categories.map((c) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(c),
                  selected: _selectedCat == c,
                  selectedColor: primary.withOpacity(0.2),
                  onSelected: (_) => setState(() => _selectedCat = c),
                ),
              )).toList(),
            ),
          ),
          const SizedBox(height: 12),
          ...filtered.map((item) => Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(item['cat']!.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primary)),
                  Text(item['source']!, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600)),
                ]),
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

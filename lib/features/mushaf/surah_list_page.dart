import 'package:flutter/material.dart';
import '../../core/database/database_helper.dart';
import '../../core/models/quran_models.dart';
import '../bookmark_khatam/bookmark_service.dart';
import '../search/search_page.dart';
import 'surah_detail_page.dart';

class SurahListPage extends StatefulWidget {
  final VoidCallback onToggleTheme;
  const SurahListPage({super.key, required this.onToggleTheme});

  @override
  State<SurahListPage> createState() => _SurahListPageState();
}

class _SurahListPageState extends State<SurahListPage> {
  late Future<List<Surah>> _surahsFuture;
  Map<String, dynamic> _lastRead = {
    'surahId': 1,
    'surahName': 'Al-Fatihah',
    'verseNumber': 1,
  };

  @override
  void initState() {
    super.initState();
    _surahsFuture = DatabaseHelper.instance.getAllSurahs();
    _loadLastRead();
  }

  Future<void> _loadLastRead() async {
    final data = await BookmarkService.getLastRead();
    if (mounted) {
      setState(() => _lastRead = data);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Al-Qur\'an Digital',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            tooltip: 'Cari Ayat',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SearchPage()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.brightness_6_outlined),
            tooltip: 'Ganti Tema Baca',
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      body: Column(
        children: [
          // Kartu Terakhir Dibaca (Last Read)
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1B5E20), Color(0xFF2E7D32)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.menu_book, color: Colors.white70, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Terakhir Dibaca',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${_lastRead['surahName']}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ayat No. ${_lastRead['verseNumber']}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
                const Icon(Icons.arrow_forward_ios, color: Colors.white, size: 18),
              ],
            ),
          ),

          // Daftar 114 Surat
          Expanded(
            child: FutureBuilder<List<Surah>>(
              future: _surahsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final surahs = snapshot.data ?? [];
                if (surahs.isEmpty) {
                  return const Center(child: Text('Memuat data Al-Qur\'an...'));
                }

                return ListView.separated(
                  itemCount: surahs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final surah = surahs[index];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 6,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFF1B5E20).withOpacity(0.1),
                        child: Text(
                          '${surah.id}',
                          style: const TextStyle(
                            color: Color(0xFF1B5E20),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Text(
                        surah.nameLatin,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${surah.revelationPlace} • ${surah.totalVerses} Ayat',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Text(
                        surah.nameArabic,
                        style: const TextStyle(
                          fontFamily: 'LPMQ',
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20),
                        ),
                      ),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SurahDetailPage(surah: surah),
                          ),
                        );
                        _loadLastRead();
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

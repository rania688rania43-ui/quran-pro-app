import 'package:flutter/material.dart';

class AppInfoPage extends StatelessWidget {
  const AppInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    return Scaffold(
      appBar: AppBar(title: const Text('Info & Panduan Aplikasi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _InfoCard(
            title: 'Perbedaan Rasm IndoPak & Rasm Utsmani',
            primary: primary,
            body: 'Secara default aplikasi ini menggunakan Rasm IndoPak yang menyerupai mushaf standar Indonesia. Anda dapat mengubahnya ke Rasm Utsmani (Madinah) di Pengaturan Baca. Perbedaannya hanya pada gaya penulisan (misalnya tanda tasydid pada Idgham Bighunnah), sedangkan bacaan dan bunyinya tetap sama.',
          ),
          _InfoCard(
            title: 'Panduan Praktis Penggunaan',
            primary: primary,
            body: '• Menandai Bookmark & Terakhir Baca: Ketuk atau tekan lama pada ayat mana saja lalu pilih menu yang muncul.\n'
                '• Menghapus Bookmark: Ketuk ayat bertanda pita oranye atau tekan lama pada daftar Bookmark.\n'
                '• Mendengarkan Murottal Offline: Tekan ikon unduh di samping nama surat pada daftar surat hingga berubah menjadi centang hijau.\n'
                '• Warna Tajwid Tidak Muncul: Pastikan fitur Teks Kontras Tinggi (High Contrast Text) di menu Aksesibilitas HP Anda dalam keadaan nonaktif.',
          ),
          _InfoCard(
            title: 'Sumber Data Terverifikasi',
            primary: primary,
            body: '• Teks Al-Qur\'an & Penandaan Tajwid: Quran.com & Tanzil International Qur\'anic Project.\n'
                '• Terjemahan Bahasa Indonesia: Kementerian Agama Republik Indonesia (Kemenag RI).\n'
                '• Audio Murattal Per Ayat: EveryAyah Project (8 Qari Internasional).\n\n'
                'Aplikasi ini merupakan sarana bantu membaca dan menghafal. Kami tetap menganjurkan merujuk kepada mushaf cetak Al-Qur\'an dan bimbingan guru/ulama.',
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final String body;
  final Color primary;
  const _InfoCard({required this.title, required this.body, required this.primary});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: primary)),
            const Divider(height: 18),
            Text(body, style: const TextStyle(fontSize: 13.5, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

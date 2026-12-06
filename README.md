# 📖 Quran Pro App (iOS & Android)

Aplikasi Al-Qur'an digital berstandar komersial dengan pendekatan **Offline-First**, tipografi mushaf resmi, dan pengalaman membaca tanpa gangguan.

## 🎯 Target Fitur Utama (MVP)
- [ ] **Offline Database:** 6.236 ayat, terjemahan Indonesia, dan indeks pencarian cepat (SQLite).
- [ ] **Mode Baca Ganda:** Tampilan daftar ayat (per surat/juz) dan tampilan mushaf per halaman.
- [ ] **Tipografi Nyaman:** Pengaturan ukuran teks Arab & terjemahan, serta tema Terang, Gelap (OLED), dan Sepia.
- [ ] **Audio Murottal:** Pemutar audio per ayat dengan *auto-scroll* dan mode pengulangan hafalan (*looping*).
- [ ] **Penanda & Progres:** Fitur *Last Read*, *Bookmark*, dan pelacak target khatam harian.

## 🛠 Tech Stack
- **Framework:** Flutter (Dart)
- **Database Lokal:** SQLite (`sqflite`)
- **State Management:** Riverpod / Bloc
- **Sumber Data & Font:** Mushaf Standar Indonesia (LPMQ Kemenag)

## 📂 Struktur Folder Proyek
```text
lib/
├── core/        # Tema, database lokal, dan fungsi utilitas
├── features/    # Fitur utama (mushaf, audio, pencarian, bookmark, pengaturan)
└── main.dart    # Titik masuk utama aplikasi
```

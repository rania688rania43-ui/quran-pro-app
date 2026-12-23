import 'package:flutter/material.dart';
import '../../../core/localization/app_lang.dart';
import '../../../core/models/quran_models.dart';

class SurahHeaderCard extends StatelessWidget {
  final Surah surah;
  final double arabicFontSize;

  const SurahHeaderCard({
    super.key,
    required this.surah,
    required this.arabicFontSize,
  });

  static const List<String> vocalizedSurahNames = [
    'الْفَاتِحَةِ', 'الْبَقَرَةِ', 'اٰلِ عِمْرٰنَ', 'النِّسَاۤءِ', 'الْمَاۤئِدَةِ', 'الْاَنْعَامِ', 'الْاَعْرَافِ', 'الْاَنْفَالِ', 'التَّوْبَةِ', 'يُوْنُسَ',
    'هُوْدٍ', 'يُوْسُفَ', 'الرَّعْدِ', 'اِبْرٰهِيْمَ', 'الْحِجْرِ', 'النَّحْلِ', 'الْاِسْرَاۤءِ', 'الْكَهْفِ', 'مَرْيَمَ', 'طٰهٰ',
    'الْاَنْبِيَاۤءِ', 'الْحَجِّ', 'الْمُؤْمِنُوْنَ', 'النُّوْرِ', 'الْفُرْقَانِ', 'الشُّعَرَاۤءِ', 'النَّمْلِ', 'الْقَصَصِ', 'الْعَنْكَبُوْتِ', 'الرُّوْمِ',
    'لُقْمٰنَ', 'السَّجْدَةِ', 'الْاَحْزَابِ', 'سَبَاٍ', 'فَاطِرٍ', 'يٰسۤ', 'الصّٰۤفّٰتِ', 'صۤ', 'الزُّمَرِ', 'غَافِرٍ',
    'فُصِّلَتْ', 'الشُّوْرٰى', 'الزُّخْرُفِ', 'الدُّخَانِ', 'الْجَاثِيَةِ', 'الْاَحْقَافِ', 'مُحَمَّدٍ', 'الْفَتْحِ', 'الْحُجُرٰتِ', 'قۤ',
    'الذّٰرِيٰتِ', 'الطُّوْرِ', 'النَّجْمِ', 'الْقَمَرِ', 'الرَّحْمٰنِ', 'الْوَاقِعَةِ', 'الْحَدِيْدِ', 'الْمُجَادَلَةِ', 'الْحَشْرِ', 'الْمُمْتَحَنَةِ',
    'الصَّفِّ', 'الْجُمُعَةِ', 'الْمُنٰفِقُوْنَ', 'التَّغَابُنِ', 'الطَّلَاقِ', 'التَّحْرِيْمِ', 'الْمُلْكِ', 'الْقَلَمِ', 'الْحَاۤقَّةِ', 'الْمَعَارِجِ',
    'نُوْحٍ', 'الْجِنِّ', 'الْمُزَّمِّلِ', 'الْمُدَّثِّرِ', 'الْقِيٰمَةِ', 'الْاِنْسَانِ', 'الْمُرْسَلٰتِ', 'النَّبَاِ', 'النّٰزِعٰتِ', 'عَبَسَ',
    'التَّكْوِيْرِ', 'الْاِنْفِطَارِ', 'الْمُطَفِّفِيْنَ', 'الْاِنْشِقَاقِ', 'الْبُرُوْجِ', 'الطَّارِقِ', 'الْاَعْلٰى', 'الْغَاشِيَةِ', 'الْفَجْرِ', 'الْبَلَدِ',
    'الشَّمْسِ', 'الَّيْلِ', 'الضُّحٰى', 'الشَّرْحِ', 'التِّيْنِ', 'الْعَلَقِ', 'الْقَدْرِ', 'الْبَيِّنَةِ', 'الزَّلْزَلَةِ', 'الْعٰدِيٰتِ',
    'الْقَارِعَةِ', 'التَّكَاثُرِ', 'الْعَصْرِ', 'الْهُمَزَةِ', 'الْفِيْلِ', 'قُرَيْشٍ', 'الْمَاعُوْنِ', 'الْكَوْثَرِ', 'الْكٰفِرُوْنَ', 'النَّصْرِ',
    'اللَّهَبِ', 'الْاِخْلَاصِ', 'الْفَلَقِ', 'النَّاسِ',
  ];

  BoxDecoration _decoration(int surahId, Color primary, bool isDark) {
    final variant = surahId % 4;
    if (isDark) {
      const darkTints = [
        Color(0xFF1A1D19),
        Color(0xFF1E1D19),
        Color(0xFF181C1C),
        Color(0xFF211E1A),
      ];
      return BoxDecoration(
        color: darkTints[variant],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12, width: 1),
      );
    }
    final lightTints = [
      primary.withOpacity(0.11),
      const Color(0xFFE7DFC9).withOpacity(0.65),
      const Color(0xFFDCE5DB).withOpacity(0.75),
      const Color(0xFFEDE2D2).withOpacity(0.70),
    ];
    return BoxDecoration(
      color: lightTints[variant],
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: primary.withOpacity(0.18), width: 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final showBasmalah = surah.id != 1 && surah.id != 9;
    final vocalizedTitle = (surah.id >= 1 && surah.id <= 114)
        ? vocalizedSurahNames[surah.id - 1]
        : surah.nameArabic;
    final headerBaseSize = arabicFontSize > 24.0 ? 24.0 : arabicFontSize;
    final titleColor = isDark ? const Color(0xFFF2EFE9) : primary;
    final subColor = isDark ? Colors.white70 : const Color(0xFF4A5550);

    return Container(
      width: double.infinity,
      height: 158,
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: _decoration(surah.id, primary, isDark),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            vocalizedTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'LPMQ',
              fontSize: headerBaseSize + 6,
              color: titleColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              AppLang.currentCode.value == 'id'
                  ? '${surah.nameLatin} • ${surah.translationId}'
                  : surah.nameLatin,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: titleColor,
                fontSize: 15.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${surah.revelationPlace.toUpperCase()} • ${surah.totalVerses} ${AppLang.t('verses').toUpperCase()}',
            maxLines: 1,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: subColor,
              fontSize: 11,
              letterSpacing: 0.6,
            ),
          ),
          if (showBasmalah) ...[
            const SizedBox(height: 5),
            Text(
              'بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ',
              maxLines: 1,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'LPMQ',
                fontSize: headerBaseSize + 2,
                color: titleColor,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

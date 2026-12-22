import 'package:flutter/material.dart';
import '../../../core/models/quran_models.dart';
import '../../audio_player/audio_service.dart';

class MushafFloatingAudioBanner extends StatelessWidget {
  final int currentSurahId;
  final List<Surah> allSurahs;
  final void Function(Surah targetSurah, int targetVerse) onJumpToPlaying;

  const MushafFloatingAudioBanner({
    super.key,
    required this.currentSurahId,
    required this.allSurahs,
    required this.onJumpToPlaying,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ValueListenableBuilder<bool>(
      valueListenable: QuranAudioService.instance.isPlayerVisible,
      builder: (_, visible, __) => ValueListenableBuilder<int>(
        valueListenable: QuranAudioService.instance.currentSurahId,
        builder: (_, playingSurahId, __) {
          if (!visible || playingSurahId == currentSurahId) {
            return const SizedBox.shrink();
          }
          final playingSurahObj = allSurahs.firstWhere(
            (s) => s.id == playingSurahId,
            orElse: () => Surah(
              id: playingSurahId,
              nameArabic: '',
              nameLatin: 'Surah $playingSurahId',
              translationId: '',
              revelationPlace: 'Mekah',
              totalVerses: 286,
            ),
          );
          return Material(
            elevation: 5,
            borderRadius: BorderRadius.circular(14),
            color: isDark ? const Color(0xFF222222) : primary,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                final activeV = QuranAudioService.instance.currentVerse.value;
                onJumpToPlaying(playingSurahObj, activeV);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ValueListenableBuilder<int>(
                        valueListenable: QuranAudioService.instance.currentVerse,
                        builder: (_, vNum, __) => Text(
                          'QS. ${playingSurahObj.nameLatin} : $vNum • ${QuranAudioService.instance.selectedReciter.value.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: QuranAudioService.instance.isPlaying,
                      builder: (_, playing, __) => IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 22),
                        onPressed: QuranAudioService.instance.togglePlayPause,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      icon: const Icon(Icons.stop_rounded, color: Colors.white, size: 20),
                      onPressed: QuranAudioService.instance.stop,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class MushafBottomAudioBar extends StatelessWidget {
  final Surah currentSurah;
  final List<Surah> allSurahs;
  final VoidCallback onOpenRepeatSettings;
  final void Function(Surah targetSurah, int targetVerse) onSwitchSurah;
  final void Function(int targetVerse) onFocusVerse;

  const MushafBottomAudioBar({
    super.key,
    required this.currentSurah,
    required this.allSurahs,
    required this.onOpenRepeatSettings,
    required this.onSwitchSurah,
    required this.onFocusVerse,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;

    return ValueListenableBuilder<bool>(
      valueListenable: QuranAudioService.instance.isPlayerVisible,
      builder: (_, visible, __) {
        if (!visible) return const SizedBox.shrink();
        final playingSurahId = QuranAudioService.instance.currentSurahId.value;
        final playingSurahObj = allSurahs.firstWhere((s) => s.id == playingSurahId, orElse: () => currentSurah);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, -2))],
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ValueListenableBuilder<String?>(
                  valueListenable: QuranAudioService.instance.downloadStatus,
                  builder: (_, dl, __) => dl == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2, color: primary)),
                              const SizedBox(width: 6),
                              Text(dl, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: primary)),
                            ],
                          ),
                        ),
                ),
                InkWell(
                  onTap: () {
                    final activeV = QuranAudioService.instance.currentVerse.value;
                    if (playingSurahId != currentSurah.id) {
                      onSwitchSurah(playingSurahObj, activeV);
                    } else {
                      onFocusVerse(activeV);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: ValueListenableBuilder<int>(
                      valueListenable: QuranAudioService.instance.currentVerse,
                      builder: (_, vNum, __) => Text(
                        'QS. ${playingSurahObj.nameLatin} : $vNum • ${QuranAudioService.instance.selectedReciter.value.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.bold, color: primary, fontSize: 12),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(icon: Icon(Icons.settings_rounded, color: primary, size: 22), onPressed: onOpenRepeatSettings),
                    IconButton(icon: const Icon(Icons.skip_previous_rounded), onPressed: QuranAudioService.instance.skipToPrevious),
                    ValueListenableBuilder<bool>(
                      valueListenable: QuranAudioService.instance.isPlaying,
                      builder: (_, playing, __) => IconButton(
                        iconSize: 36,
                        icon: Icon(playing ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded, color: primary),
                        onPressed: QuranAudioService.instance.togglePlayPause,
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.skip_next_rounded), onPressed: QuranAudioService.instance.skipToNext),
                    IconButton(icon: const Icon(Icons.stop_rounded), onPressed: QuranAudioService.instance.stop),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}


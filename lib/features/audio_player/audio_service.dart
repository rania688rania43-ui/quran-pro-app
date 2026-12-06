import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class QuranAudioService {
  static final QuranAudioService instance = QuranAudioService._init();
  final AudioPlayer _player = AudioPlayer();

  final ValueNotifier<int?> playingVerse = ValueNotifier<int?>(null);
  final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  final ValueNotifier<int> repeatTarget = ValueNotifier<int>(1);
  // Default selalu 1.0x (Normal) setiap kali aplikasi dibuka
  final ValueNotifier<double> playbackSpeed = ValueNotifier<double>(1.0);

  int _currentSurahId = 1;
  int _totalVerses = 7;
  int _currentRepeatCount = 0;

  QuranAudioService._init() {
    _player.setAudioContext(
      AudioContext(
        android: const AudioContextAndroid(
          isSpeakerphoneOn: true,
          stayAwake: true,
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gain,
        ),
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
      ),
    );
    _player.onPlayerComplete.listen((_) => _handleVerseFinished());
  }

  static const List<int> _surahVerseOffsets = [
    0, 7, 293, 493, 669, 789, 954, 1160, 1235, 1364, 1473, 1596, 1707, 1750,
    1802, 1901, 2029, 2140, 2250, 2348, 2483, 2595, 2673, 2791, 2855, 2932,
    3159, 3252, 3340, 3409, 3469, 3503, 3533, 3606, 3660, 3705, 3788, 3970,
    4058, 4133, 4218, 4272, 4325, 4414, 4473, 4510, 4545, 4583, 4612, 4630,
    4675, 4735, 4784, 4846, 4901, 4979, 5075, 5104, 5126, 5150, 5163, 5177,
    5188, 5199, 5217, 5229, 5241, 5271, 5323, 5375, 5419, 5447, 5475, 5495,
    5551, 5591, 5622, 5672, 5712, 5758, 5800, 5829, 5848, 5884, 5909, 5931,
    5948, 5967, 5993, 6023, 6043, 6058, 6079, 6090, 6098, 6106, 6125, 6130,
    6138, 6146, 6157, 6168, 6176, 6179, 6188, 6193, 6197, 6204, 6207, 6213,
    6216, 6221, 6225, 6230
  ];

  String _buildAudioUrl(int surahId, int verseNumber) {
    final globalAyah = _surahVerseOffsets[surahId - 1] + verseNumber;
    const host = 'cdn.' 'islamic.network';
    const path = '/quran/audio/128/ar.alafasy/';
    return 'https://$host$path$globalAyah.mp3';
  }

  Future<void> playSurahFromVerse(int surahId, int verseNumber, int totalVerses) async {
    _currentSurahId = surahId;
    _totalVerses = totalVerses;
    _currentRepeatCount = 1;
    await _playSingle(surahId, verseNumber);
  }

  Future<void> _playSingle(int surahId, int verseNumber) async {
    await _player.stop();
    playingVerse.value = verseNumber;
    isPlaying.value = true;
    await _player.setPlaybackRate(playbackSpeed.value);
    await _player.play(UrlSource(_buildAudioUrl(surahId, verseNumber)));
  }

  Future<void> _handleVerseFinished() async {
    final current = playingVerse.value;
    if (current == null) return;
    final target = repeatTarget.value;
    if (target == 0 || _currentRepeatCount < target) {
      if (target != 0) _currentRepeatCount++;
      await _playSingle(_currentSurahId, current);
    } else if (current < _totalVerses) {
      _currentRepeatCount = 1;
      await _playSingle(_currentSurahId, current + 1);
    } else {
      await stop();
    }
  }

  Future<void> cycleSpeed() async {
    const speeds = [0.75, 1.0, 1.25, 1.5];
    final nextIdx = (speeds.indexOf(playbackSpeed.value) + 1) % speeds.length;
    playbackSpeed.value = speeds[nextIdx];
    if (isPlaying.value) await _player.setPlaybackRate(playbackSpeed.value);
  }

  Future<void> togglePauseResume() async {
    if (isPlaying.value) {
      await _player.pause();
      isPlaying.value = false;
    } else if (playingVerse.value != null) {
      await _player.resume();
      isPlaying.value = true;
    }
  }

  Future<void> playNext() async {
    final current = playingVerse.value;
    if (current != null && current < _totalVerses) {
      _currentRepeatCount = 1;
      await _playSingle(_currentSurahId, current + 1);
    }
  }

  Future<void> playPrevious() async {
    final current = playingVerse.value;
    if (current != null && current > 1) {
      _currentRepeatCount = 1;
      await _playSingle(_currentSurahId, current - 1);
    }
  }

  void cycleRepeatMode() {
    repeatTarget.value = repeatTarget.value == 1 ? 3 : (repeatTarget.value == 3 ? 0 : 1);
  }

  Future<void> stop() async {
    await _player.stop();
    playingVerse.value = null;
    isPlaying.value = false;
    _currentRepeatCount = 0;
  }
}

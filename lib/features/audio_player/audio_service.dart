import 'package:just_audio/just_audio.dart';

class QuranAudioService {
  static final QuranAudioService instance = QuranAudioService._init();
  final AudioPlayer _player = AudioPlayer();

  QuranAudioService._init();

  AudioPlayer get player => _player;

  // Format URL audio resmi EveryAyah (Mishary Rashid Alafasy 128kbps)
  String _buildAudioUrl(int surahId, int verseNumber) {
    final surahStr = surahId.toString().padLeft(3, '0');
    final verseStr = verseNumber.toString().padLeft(3, '0');
    return 'https://everyayah.com';
  }

  // Putar satu ayat tertentu
  Future<void> playVerse(int surahId, int verseNumber, {bool loop = false}) async {
    final url = _buildAudioUrl(surahId, verseNumber);
    await _player.setUrl(url);
    await _player.setLoopMode(loop ? LoopMode.one : LoopMode.off);
    await _player.play();
  }

  // Hentikan audio
  Future<void> stop() async {
    await _player.stop();
  }
}

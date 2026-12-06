import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class QuranAudioService {
  static final QuranAudioService instance = QuranAudioService._init();
  final AudioPlayer _player = AudioPlayer();

  final ValueNotifier<int> currentSurahId = ValueNotifier<int>(1);
  final ValueNotifier<int> currentVerse = ValueNotifier<int>(1);
  final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  final ValueNotifier<int> repeatTarget = ValueNotifier<int>(1);
  final ValueNotifier<double> playbackSpeed = ValueNotifier<double>(1.0);
  final ValueNotifier<int?> stopTargetSurah = ValueNotifier<int?>(null);
  final ValueNotifier<int?> stopTargetVerse = ValueNotifier<int?>(null);

  int _currentRepeatCount = 0;

  static const List<int> surahVerseCounts = [
    7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128,
    111, 110, 98, 135, 112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73,
    54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60,
    49, 62, 55, 78, 96, 29, 22, 24, 13, 14, 11, 11, 18, 12, 12, 30, 52, 52,
    44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, 29, 19, 36, 25, 22, 17, 19,
    26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11, 11, 8, 3, 9, 5, 4, 7, 3,
    6, 3, 5, 4, 5, 6
  ];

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

  QuranAudioService._init() {
    _player.setAudioContext(AudioContext(
      android: const AudioContextAndroid(isSpeakerphoneOn: true, stayAwake: true, contentType: AndroidContentType.speech, usageType: AndroidUsageType.media, audioFocus: AndroidAudioFocus.gain),
      iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
    ));
    _player.onPlayerComplete.listen((_) => _handleVerseFinished());
  }

  int _globalAyah(int surahId, int verseNumber) => _surahVerseOffsets[surahId - 1] + verseNumber;

  String _buildAudioUrl(int globalAyah) {
    const host = 'cdn.' 'islamic.network';
    return 'https://$host/quran/audio/128/ar.alafasy/$globalAyah.mp3';
  }

  Future<File> _localAudioFile(int globalAyah) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/murottal_alafasy');
    if (!await folder.exists()) await folder.create(recursive: true);
    return File('${folder.path}/$globalAyah.mp3');
  }

  Future<void> _downloadAndCache(int globalAyah) async {
    final file = await _localAudioFile(globalAyah);
    if (await file.exists() && await file.length() > 1000) return;
    final client = HttpClient();
    final req = await client.getUrl(Uri.parse(_buildAudioUrl(globalAyah)));
    final res = await req.close();
    if (res.statusCode == 200) {
      final bytes = await consolidateHttpClientResponseBytes(res);
      await file.writeAsBytes(bytes, flush: true);
    }
  }

  Future<void> downloadSurah(int surahId, void Function(int done, int total) onProgress) async {
    final total = surahVerseCounts[surahId - 1];
    for (int v = 1; v <= total; v++) {
      await _downloadAndCache(_globalAyah(surahId, v));
      onProgress(v, total);
    }
  }

  Future<void> playSurahFromVerse(int surahId, int verseNumber) async {
    _currentRepeatCount = 1;
    await _playSingle(surahId, verseNumber);
  }

  Future<void> _playSingle(int surahId, int verseNumber) async {
    await _player.stop();
    currentSurahId.value = surahId;
    currentVerse.value = verseNumber;
    isPlaying.value = true;
    await _player.setPlaybackRate(playbackSpeed.value);
    final gAyah = _globalAyah(surahId, verseNumber);
    final localFile = await _localAudioFile(gAyah);
    if (await localFile.exists() && await localFile.length() > 1000) {
      await _player.play(DeviceFileSource(localFile.path));
    } else {
      await _player.play(UrlSource(_buildAudioUrl(gAyah)));
      _downloadAndCache(gAyah); // Simpan otomatis ke memori HP di latar belakang
    }
  }

  Future<void> _handleVerseFinished() async {
    if (!isPlaying.value) return;
    final sId = currentSurahId.value;
    final vNum = currentVerse.value;
    final maxInSurah = surahVerseCounts[sId - 1];
    final targetRep = repeatTarget.value;
    if (targetRep == 0 || _currentRepeatCount < targetRep) {
      if (targetRep != 0) _currentRepeatCount++;
      await _playSingle(sId, vNum);
      return;
    }
    if ((stopTargetSurah.value == -1 && vNum >= maxInSurah) ||
        (stopTargetSurah.value != null && stopTargetSurah.value! > 0 && sId == stopTargetSurah.value && vNum >= (stopTargetVerse.value ?? maxInSurah))) {
      await stop();
      return;
    }
    _currentRepeatCount = 1;
    if (vNum < maxInSurah) {
      await _playSingle(sId, vNum + 1);
    } else if (sId < 114) {
      await _playSingle(sId + 1, 1);
    } else {
      await stop();
    }
  }

  Future<void> togglePlayPause() async {
    if (isPlaying.value) {
      await _player.pause();
      isPlaying.value = false;
    } else {
      await _playSingle(currentSurahId.value, currentVerse.value);
    }
  }

  Future<void> playNext() async {
    final sId = currentSurahId.value;
    final vNum = currentVerse.value;
    _currentRepeatCount = 1;
    if (vNum < surahVerseCounts[sId - 1]) await _playSingle(sId, vNum + 1);
    else if (sId < 114) await _playSingle(sId + 1, 1);
  }

  Future<void> playPrevious() async {
    final sId = currentSurahId.value;
    final vNum = currentVerse.value;
    _currentRepeatCount = 1;
    if (vNum > 1) await _playSingle(sId, vNum - 1);
    else if (sId > 1) await _playSingle(sId - 1, surahVerseCounts[sId - 2]);
  }

  Future<void> cycleSpeed() async {
    const speeds = [0.75, 1.0, 1.25, 1.5];
    playbackSpeed.value = speeds[(speeds.indexOf(playbackSpeed.value) + 1) % speeds.length];
    if (isPlaying.value) await _player.setPlaybackRate(playbackSpeed.value);
  }

  void cycleRepeatMode() {
    repeatTarget.value = repeatTarget.value == 1 ? 3 : (repeatTarget.value == 3 ? 0 : 1);
  }

  void setStopLimit(int? surahId, int? verseNumber) {
    stopTargetSurah.value = surahId;
    stopTargetVerse.value = verseNumber;
  }

  Future<void> stop() async {
    await _player.stop();
    isPlaying.value = false;
    _currentRepeatCount = 0;
  }
}

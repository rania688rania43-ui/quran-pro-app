import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

@pragma('vm:entry-point')
void onMurottalNotificationAction(NotificationResponse details) {
  final id = details.actionId ?? '';
  if (id == 'murottal_prev') {
    QuranAudioService.instance.skipToPrevious();
  } else if (id == 'murottal_toggle') {
    QuranAudioService.instance.togglePlayPause();
  } else if (id == 'murottal_stop') {
    QuranAudioService.instance.stop();
  }
}
class ReciterOption {
  final String id;
  final String name;
  final String folder;
  const ReciterOption({required this.id, required this.name, required this.folder});
}

class PlaylistSegment {
  final int surahId;
  final String surahName;
  final int startVerse;
  final int endVerse;
  final int repeatCount;
  const PlaylistSegment({required this.surahId, required this.surahName, required this.startVerse, required this.endVerse, this.repeatCount = 1});
}

class QuranAudioService extends BaseAudioHandler with SeekHandler {
  static final QuranAudioService instance = QuranAudioService._init();
  final AudioPlayer _player = AudioPlayer();
  final FlutterLocalNotificationsPlugin _mediaNotif = FlutterLocalNotificationsPlugin();
  bool _mediaNotifReady = false;

  static const List<ReciterOption> reciters = [
    ReciterOption(id: 'alafasy', name: 'Mishary Rashid', folder: 'Alafasy_64kbps'),
    ReciterOption(id: 'sudais', name: 'Abdul Rahman Al-Sudais', folder: 'Abdurrahmaan_As-Sudais_64kbps'),
    ReciterOption(id: 'muaiqly', name: 'Maher Al-Muaiqly', folder: 'Maher_AlMuaiqly_64kbps'),
    ReciterOption(id: 'ghamdi', name: 'Saad Al-Ghamdi', folder: 'Ghamadi_40kbps'),
    ReciterOption(id: 'husary', name: 'Mahmoud Khalil Al-Husary', folder: 'Husary_64kbps'),
    ReciterOption(id: 'rifai', name: 'Hani Ar-Rifai', folder: 'Hani_Rifai_64kbps'),
    ReciterOption(id: 'abbad', name: 'Fares Abbad', folder: 'Fares_Abbad_64kbps'),
    ReciterOption(id: 'jibril', name: 'Muhammad Jibril', folder: 'Muhammad_Jibreel_64kbps'),
  ];

  final ValueNotifier<int> currentSurahId = ValueNotifier<int>(1);
  final ValueNotifier<int> currentVerse = ValueNotifier<int>(1);
  final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isPlayerVisible = ValueNotifier<bool>(false);
  final ValueNotifier<int> repeatTarget = ValueNotifier<int>(1);
  final ValueNotifier<int> playlistRepeatTarget = ValueNotifier<int>(0);
  final ValueNotifier<int> overallRepeatTarget = ValueNotifier<int>(0);
  final ValueNotifier<int> rangeStartSurah = ValueNotifier<int>(1);
  final ValueNotifier<int> rangeStartVerse = ValueNotifier<int>(1);
  final ValueNotifier<int> rangeEndSurah = ValueNotifier<int>(114);
  final ValueNotifier<int> rangeEndVerse = ValueNotifier<int>(6);
  final ValueNotifier<double> playbackSpeed = ValueNotifier<double>(1.0);
  final ValueNotifier<ReciterOption> selectedReciter = ValueNotifier<ReciterOption>(reciters[0]);
  final ValueNotifier<String?> downloadStatus = ValueNotifier<String?>(null);
  final ValueNotifier<Set<int>> downloadedSurahIds = ValueNotifier<Set<int>>({});
  final ValueNotifier<int?> downloadingSurahId = ValueNotifier<int?>(null);
  final ValueNotifier<String?> activePlaylistTitle = ValueNotifier<String?>(null);
  final ValueNotifier<int> activeQueueIndex = ValueNotifier<int>(-1);

  int _currentRepeatCount = 0;
  int _overallLoopDone = 1;
  bool _playingBasmalahIntro = false;
  List<PlaylistSegment> _activeQueue = [];
  int _queueIndex = 0;
  int _playlistLoopDone = 1;
  static const List<int> surahVerseCounts = [
    7, 286, 200, 176, 120, 165, 206, 75, 129, 109, 123, 111, 43, 52, 99, 128,
    111, 110, 98, 135, 112, 78, 118, 64, 77, 227, 93, 88, 69, 60, 34, 30, 73,
    54, 45, 83, 182, 88, 75, 85, 54, 53, 89, 59, 37, 35, 38, 29, 18, 45, 60,
    49, 62, 55, 78, 96, 29, 22, 24, 13, 14, 11, 11, 18, 12, 12, 30, 52, 52,
    44, 28, 28, 20, 56, 40, 31, 50, 40, 46, 42, 29, 19, 36, 25, 22, 17, 19,
    26, 30, 20, 15, 21, 11, 8, 8, 19, 5, 8, 8, 11, 11, 8, 3, 9, 5, 4, 7, 3,
    6, 3, 5, 4, 5, 6
  ];

  QuranAudioService._init() {
    _loadReciterPref();
    _player.setPlayerMode(PlayerMode.mediaPlayer);
    _player.setAudioContext(AudioContext(
      android: const AudioContextAndroid(isSpeakerphoneOn: false, stayAwake: true, contentType: AndroidContentType.music, usageType: AndroidUsageType.media, audioFocus: AndroidAudioFocus.none),
      iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
    ));
    _player.onPlayerComplete.listen((_) => _handleVerseFinished());
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!isPlaying.value) {
      await stop();
    }
  }
  Future<void> _loadReciterPref() async {
    final prefs = await SharedPreferences.getInstance();
    final savedId = prefs.getString('selected_reciter_id') ?? 'alafasy';
    selectedReciter.value = reciters.firstWhere((r) => r.id == savedId, orElse: () => reciters[0]);
  }

  Future<void> setReciter(ReciterOption reciter) async {
    selectedReciter.value = reciter;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('selected_reciter_id', reciter.id);
  }

  String _buildAudioUrl(int surahId, int verseNumber) {
    final sStr = surahId.toString().padLeft(3, '0');
    final vStr = verseNumber.toString().padLeft(3, '0');
    final dot = String.fromCharCode(46);
    final host = 'everyayah${dot}com';
    return 'https://$host/data/${selectedReciter.value.folder}/$sStr$vStr.mp3';
  }

  Future<File> _localAudioFile(int surahId, int verseNumber) async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/murottal_${selectedReciter.value.id}');
    if (!await folder.exists()) await folder.create(recursive: true);
    final sStr = surahId.toString().padLeft(3, '0');
    final vStr = verseNumber.toString().padLeft(3, '0');
    return File('${folder.path}/$sStr$vStr.mp3');
  }

  Future<bool> isSurahDownloaded(int surahId) async {
    final total = surahVerseCounts[surahId - 1];
    final first = await _localAudioFile(surahId, 1);
    final last = await _localAudioFile(surahId, total);
    return (await first.exists()) && (await last.exists());
  }

  Future<void> refreshDownloadedSurahs() async {
    final done = <int>{};
    for (int s = 1; s <= 114; s++) {
      if (await isSurahDownloaded(s)) done.add(s);
    }
    downloadedSurahIds.value = done;
  }

  static final HttpClient _sharedClient = HttpClient()
    ..autoUncompress = true
    ..maxConnectionsPerHost = 12;

  Future<void> _downloadAndCache(int surahId, int verseNumber, {bool showBadge = true}) async {
    final file = await _localAudioFile(surahId, verseNumber);
    if (await file.exists() && await file.length() > 1000) return;
    if (showBadge) {
      downloadingSurahId.value = surahId;
      downloadStatus.value = 'Mengunduh ${selectedReciter.value.name} • QS.$surahId:$verseNumber...';
    }
    try {
      final req = await _sharedClient.getUrl(Uri.parse(_buildAudioUrl(surahId, verseNumber)));
      final res = await req.close();
      if (res.statusCode == 200) {
        final bytes = await consolidateHttpClientResponseBytes(res);
        if (bytes.length > 1000) {
          await file.writeAsBytes(bytes, flush: true);
        }
      }
    } catch (_) {} finally {
      if (showBadge) {
        downloadingSurahId.value = null;
        downloadStatus.value = null;
      }
    }
  }

  Future<void> downloadSurah(int surahId, void Function(int done, int total) onProgress) async {
    downloadingSurahId.value = surahId;
    final total = surahVerseCounts[surahId - 1];
    int completed = 0;
    const batchSize = 12;

    for (int start = 1; start <= total; start += batchSize) {
      final end = (start + batchSize - 1 > total) ? total : start + batchSize - 1;
      final futures = <Future<void>>[];
      for (int v = start; v <= end; v++) {
        futures.add(_downloadAndCache(surahId, v, showBadge: false).then((_) {
          completed++;
          final pct = ((completed / total) * 100).round();
          downloadStatus.value = 'Mengunduh ${selectedReciter.value.name} • $pct% ($completed/$total ayat)';
          onProgress(completed, total);
        }));
      }
      await Future.wait(futures);
    }

    downloadedSurahIds.value = {...downloadedSurahIds.value, surahId};
    downloadingSurahId.value = null;
    downloadStatus.value = null;
  }

  Future<void> _ensureMediaNotifInit() async {
    if (_mediaNotifReady) return;
    try {
      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      );
      await _mediaNotif.initialize(
        initSettings,
        onDidReceiveNotificationResponse: onMurottalNotificationAction,
        onDidReceiveBackgroundNotificationResponse: onMurottalNotificationAction,
      );
      _mediaNotifReady = true;
    } catch (_) {}
  }

  Future<void> _updateMediaNotification(int surahId, int verseNumber, bool playing) async {
    mediaItem.add(MediaItem(
      id: '$surahId:$verseNumber',
      album: selectedReciter.value.name,
      title: 'QS. Surah $surahId : Ayat $verseNumber',
      artist: selectedReciter.value.name,
    ));
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        playing ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ],
      playing: playing,
      processingState: AudioProcessingState.ready,
    ));

    if (!Platform.isAndroid) return;
    try {
      await _ensureMediaNotifInit();
      final androidDetails = AndroidNotificationDetails(
        'quran_murottal_player_v1',
        'Pemutar Murottal Al-Quran',
        channelDescription: 'Kontrol pemutar murottal di latar belakang',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: playing,
        onlyAlertOnce: true,
        showWhen: false,
        visibility: NotificationVisibility.public,
        actions: <AndroidNotificationAction>[
          const AndroidNotificationAction('murottal_prev', 'Prev', showsUserInterface: false, cancelNotification: false),
          AndroidNotificationAction('murottal_toggle', playing ? 'Pause' : 'Play', showsUserInterface: false, cancelNotification: false),
          const AndroidNotificationAction('murottal_stop', 'Stop', showsUserInterface: false, cancelNotification: true),
        ],
      );
      await _mediaNotif.show(
        707,
        'Qori: ${selectedReciter.value.name}',
        'QS. Surah $surahId : Ayat $verseNumber',
        NotificationDetails(android: androidDetails),
      );
    } catch (_) {}
  }
  bool _storageFull = false;

  Future<bool> _hasEnoughStorage() async {
    if (_storageFull) return false;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final res = await Process.run('df', ['-k', dir.path]);
      final lines = res.stdout.toString().trim().split('\n');
      if (lines.length >= 2) {
        final cols = lines.last.trim().split(RegExp(r'\s+'));
        if (cols.length >= 4) {
          final availKb = int.tryParse(cols[3]) ?? 999999;
          if (availKb < 102400) {
            _storageFull = true;
            return false;
          }
        }
      }
    } catch (_) {}
    return true;
  }

  Future<void> _autoDownloadSurahSafe(int surahId) async {
    if (surahId == 1 && _playingBasmalahIntro) return;
    if (downloadingSurahId.value != null || await isSurahDownloaded(surahId)) return;
    if (!await _hasEnoughStorage()) return;

    try {
      await downloadSurah(surahId, (_, __) {});
    } on FileSystemException {
      _storageFull = true;
      downloadingSurahId.value = null;
      downloadStatus.value = null;
    } catch (_) {
      downloadingSurahId.value = null;
      downloadStatus.value = null;
    }
  }

  Future<void> _playAudioTrack(int trackSurahId, int trackVerseNumber) async {
    await _player.setPlaybackRate(playbackSpeed.value);
    final localFile = await _localAudioFile(trackSurahId, trackVerseNumber);
    if (await localFile.exists() && await localFile.length() > 1000) {
      await _player.play(DeviceFileSource(localFile.path));
    } else {
      await _player.play(UrlSource(_buildAudioUrl(trackSurahId, trackVerseNumber)));
    }
    isPlaying.value = true;
    if (!_playingBasmalahIntro) {
      _autoDownloadSurahSafe(trackSurahId);
    }
  }

  Future<void> playSurahFromVerse(int surahId, int verseNumber) async {
    _activeQueue = [];
    activePlaylistTitle.value = null;
    activeQueueIndex.value = -1;
    _currentRepeatCount = 1;
    await _playSingle(surahId, verseNumber);
  }

  Future<void> playPlaylistQueue(List<PlaylistSegment> segments, {String? playlistTitle, int startIndex = 0}) async {
    if (segments.isEmpty) return;
    _activeQueue = segments;
    _queueIndex = startIndex.clamp(0, segments.length - 1);
    activePlaylistTitle.value = playlistTitle;
    activeQueueIndex.value = _queueIndex;
    _playlistLoopDone = 1;
    _currentRepeatCount = 1;
    final firstSeg = segments[_queueIndex];
    await _playSingle(firstSeg.surahId, firstSeg.startVerse);
    if (_queueIndex + 1 < segments.length) {
      _downloadAndCache(segments[_queueIndex + 1].surahId, segments[_queueIndex + 1].startVerse, showBadge: false);
    }
  }

  Future<void> _playSingle(int surahId, int verseNumber) async {
    currentVerse.value = verseNumber;
    currentSurahId.value = surahId;
    isPlaying.value = true;
    isPlayerVisible.value = true;
    _updateMediaNotification(surahId, verseNumber, true);

    if (verseNumber == 1 && surahId != 1 && surahId != 9 && _currentRepeatCount == 1) {
      _playingBasmalahIntro = true;
      await _playAudioTrack(1, 1);
      return;
    }
    _playingBasmalahIntro = false;
    await _playAudioTrack(surahId, verseNumber);
  }

  Future<void> _handleVerseFinished() async {
    if (!isPlayerVisible.value) return;
    final sId = currentSurahId.value;
    final vNum = currentVerse.value;
    if (_playingBasmalahIntro) {
      _playingBasmalahIntro = false;
      await _playAudioTrack(sId, vNum);
      return;
    }

    if (_activeQueue.isNotEmpty) {
      final seg = _activeQueue[_queueIndex];
      if (vNum < seg.endVerse) {
        await _playSingle(sId, vNum + 1);
      } else if (_currentRepeatCount < seg.repeatCount) {
        _currentRepeatCount++;
        await _playSingle(seg.surahId, seg.startVerse);
      } else if (_queueIndex + 1 < _activeQueue.length) {
        _queueIndex++;
        activeQueueIndex.value = _queueIndex;
        _currentRepeatCount = 1;
        final nextSeg = _activeQueue[_queueIndex];
        await _playSingle(nextSeg.surahId, nextSeg.startVerse);
        if (_queueIndex + 1 < _activeQueue.length) {
          _downloadAndCache(_activeQueue[_queueIndex + 1].surahId, _activeQueue[_queueIndex + 1].startVerse, showBadge: false);
        }
      } else if (playlistRepeatTarget.value == 0 || _playlistLoopDone < playlistRepeatTarget.value) {
        if (playlistRepeatTarget.value != 0) _playlistLoopDone++;
        _queueIndex = 0;
        activeQueueIndex.value = 0;
        _currentRepeatCount = 1;
        await _playSingle(_activeQueue[0].surahId, _activeQueue[0].startVerse);
      } else {
        await stop();
      }
      return;
    }

    final maxInSurah = surahVerseCounts[sId - 1];
    final targetRep = repeatTarget.value;
    if (targetRep == 0 || _currentRepeatCount < targetRep) {
      if (targetRep != 0) _currentRepeatCount++;
      await _playSingle(sId, vNum);
      return;
    }
    _currentRepeatCount = 1;

    final endS = rangeEndSurah.value;
    final endV = rangeEndVerse.value.clamp(1, surahVerseCounts[endS - 1]);
    final reachedEnd = (sId > endS) || (sId == endS && vNum >= endV);
    if (reachedEnd) {
      final overallRep = overallRepeatTarget.value;
      if (overallRep == 0 || _overallLoopDone < overallRep) {
        if (overallRep != 0) _overallLoopDone++;
        final startS = rangeStartSurah.value;
        final startV = rangeStartVerse.value.clamp(1, surahVerseCounts[startS - 1]);
        await _playSingle(startS, startV);
      } else {
        _overallLoopDone = 1;
        await stop();
      }
      return;
    }

    if (vNum < maxInSurah) {
      await _playSingle(sId, vNum + 1);
    } else if (sId < 114) {
      await _playSingle(sId + 1, 1);
    } else {
      await _playSingle(rangeStartSurah.value, rangeStartVerse.value);
    }
  }

  Future<void> togglePlayPause() async => isPlaying.value ? await pause() : await play();

  @override
  Future<void> play() async {
    await _player.resume();
    isPlaying.value = true;
    isPlayerVisible.value = true;
    _updateMediaNotification(currentSurahId.value, currentVerse.value, true);
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    isPlaying.value = false;
    _updateMediaNotification(currentSurahId.value, currentVerse.value, false);
  }

  @override
  Future<void> skipToNext() async {
    final sId = currentSurahId.value;
    final vNum = currentVerse.value;
    _currentRepeatCount = 1;

    if (_activeQueue.isNotEmpty) {
      final seg = _activeQueue[_queueIndex];
      if (vNum < seg.endVerse) {
        await _playSingle(sId, vNum + 1);
      } else if (_queueIndex + 1 < _activeQueue.length) {
        _queueIndex++;
        activeQueueIndex.value = _queueIndex;
        final nextSeg = _activeQueue[_queueIndex];
        await _playSingle(nextSeg.surahId, nextSeg.startVerse);
      }
      return;
    }

    final endS = rangeEndSurah.value;
    final endV = rangeEndVerse.value.clamp(1, surahVerseCounts[endS - 1]);
    if (sId > endS || (sId == endS && vNum >= endV)) {
      if (overallRepeatTarget.value == 0) {
        final startS = rangeStartSurah.value;
        final startV = rangeStartVerse.value.clamp(1, surahVerseCounts[startS - 1]);
        await _playSingle(startS, startV);
      }
      return;
    }

    if (vNum < surahVerseCounts[sId - 1]) {
      await _playSingle(sId, vNum + 1);
    } else if (sId < 114) {
      await _playSingle(sId + 1, 1);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    final sId = currentSurahId.value;
    final vNum = currentVerse.value;
    _currentRepeatCount = 1;

    if (_activeQueue.isNotEmpty) {
      final seg = _activeQueue[_queueIndex];
      if (vNum > seg.startVerse) {
        await _playSingle(sId, vNum - 1);
      } else if (_queueIndex > 0) {
        _queueIndex--;
        activeQueueIndex.value = _queueIndex;
        final prevSeg = _activeQueue[_queueIndex];
        await _playSingle(prevSeg.surahId, prevSeg.endVerse);
      }
      return;
    }

    final startS = rangeStartSurah.value;
    final startV = rangeStartVerse.value.clamp(1, surahVerseCounts[startS - 1]);
    if (sId < startS || (sId == startS && vNum <= startV)) {
      await _playSingle(startS, startV);
      return;
    }

    if (vNum > 1) {
      await _playSingle(sId, vNum - 1);
    } else if (sId > 1) {
      await _playSingle(sId - 1, surahVerseCounts[sId - 2]);
    }
  }

  Future<void> setSpeed(double newSpeed) async {
    playbackSpeed.value = newSpeed;
    if (isPlaying.value) await _player.setPlaybackRate(newSpeed);
  }

  Future<void> applyRepeatSettings({
    required int startSurah,
    required int startVerse,
    required int endSurah,
    required int endVerse,
    required int perAyahRepeat,
    required int overallRepeat,
    required double speed,
    bool startPlaying = true,
  }) async {
    rangeStartSurah.value = startSurah;
    rangeStartVerse.value = startVerse;
    rangeEndSurah.value = endSurah;
    rangeEndVerse.value = endVerse;
    repeatTarget.value = perAyahRepeat;
    overallRepeatTarget.value = overallRepeat;
    _overallLoopDone = 1;
    _currentRepeatCount = 1;
    await setSpeed(speed);
    if (startPlaying) {
      await playSurahFromVerse(startSurah, startVerse);
    }
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    isPlaying.value = false;
    isPlayerVisible.value = false;
    _playingBasmalahIntro = false;
    _activeQueue = [];
    activePlaylistTitle.value = null;
    activeQueueIndex.value = -1;
    _currentRepeatCount = 0;
    downloadStatus.value = null;
    playbackState.add(playbackState.value.copyWith(playing: false, processingState: AudioProcessingState.idle));
    try {
      await _mediaNotif.cancel(707);
    } catch (_) {}
  }
}

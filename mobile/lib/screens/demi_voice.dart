import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';

import '../data/api.dart';
import '../env.dart';

// Demi's voice, as on the web: a young, playful one from the voice function
// (Google, cached, free up to a monthly allowance), or the phone's voice,
// pitched up, when that is off, slow or used up.
class DemiVoice {
  final _tts = FlutterTts();
  VideoPlayerController? _player;
  int _seq = 0;
  bool _ready = false;
  bool speaking = false; // sound is playing now
  static DateTime _cloudOffUntil = DateTime(2000);

  static const _cloudWait = Duration(seconds: 6);
  static const _cloudRetry = Duration(minutes: 10);

  Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setLanguage('en-IN');
      await _tts.setSpeechRate(defaultTargetPlatform == TargetPlatform.iOS ? 0.52 : 0.5);
      await _tts.setPitch(1.3);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _brightVoice();
        await _tts.setSharedInstance(true);
        await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [IosTextToSpeechAudioCategoryOptions.mixWithOthers, IosTextToSpeechAudioCategoryOptions.duckOthers]);
      }
    } catch (_) {}
  }

  // The iPhone's Indian English voice (Rishi) is deep: Demi sounds young, so
  // pick a higher voice, Indian English first, then British, then any
  // English; the best quality installed.
  Future<void> _brightVoice() async {
    final all = [for (final v in (await _tts.getVoices as List? ?? const [])) if (v is Map) Map<String, dynamic>.from(v)];
    int rank(Map<String, dynamic> v) {
      final locale = '${v['locale']}';
      final lang = locale == 'en-IN' ? 0 : locale == 'en-GB' ? 1 : locale.startsWith('en') ? 2 : 9;
      final q = switch ('${v['quality']}') { 'premium' => 0, 'enhanced' => 1, _ => 2 };
      return lang * 10 + q;
    }
    final women = all.where((v) => v['gender'] == 'female' && rank(v) < 90).toList()..sort((a, b) => rank(a).compareTo(rank(b)));
    final pick = women.firstOrNull;
    if (pick == null) return;
    await _tts.setVoice({'name': '${pick['name']}', 'locale': '${pick['locale']}', if (pick['identifier'] != null) 'identifier': '${pick['identifier']}'});
  }

  // Stops whatever is being said.
  Future<void> stop() async {
    _seq++;
    speaking = false;
    final p = _player;
    _player = null;
    try {
      await _tts.stop();
    } catch (_) {}
    await p?.dispose();
  }

  // Says [text]. [onStart] runs when the sound begins; the future ends when
  // it is finished (or was stopped). mood: pleased, concerned, sorry or ''.
  Future<void> say(String schoolId, String text, String mood, {required void Function() onStart}) async {
    await stop();
    final n = ++_seq;
    await _init();
    if (DateTime.now().isAfter(_cloudOffUntil)) {
      try {
        final bytes = await _cloud(schoolId, text, mood).timeout(_cloudWait);
        if (n != _seq) return;
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/demi-$n.mp3');
        await file.writeAsBytes(bytes, flush: true);
        final p = VideoPlayerController.file(file);
        await p.initialize();
        if (n != _seq) return await p.dispose();
        _player = p;
        // Over when the player says it reached the end. (Not when it stops
        // "playing": an iPhone reports that for a moment while it buffers.)
        final done = Completer<void>();
        void tick() {
          final v = p.value;
          final atEnd = v.duration > Duration.zero && v.position >= v.duration - const Duration(milliseconds: 80);
          if ((v.isCompleted || v.hasError || (atEnd && !v.isPlaying)) && !done.isCompleted) done.complete();
        }

        p.addListener(tick);
        await p.play();
        speaking = true;
        onStart();
        await done.future.timeout(p.value.duration + const Duration(seconds: 2), onTimeout: () {});
        p.removeListener(tick);
        if (n == _seq) speaking = false;
        return;
      } catch (_) {
        if (n != _seq) return;
        _cloudOffUntil = DateTime.now().add(_cloudRetry);
      }
    }
    // The phone's own voice.
    if (n != _seq) return;
    speaking = true;
    onStart();
    try {
      await _tts.speak(text);
    } catch (_) {}
    if (n == _seq) speaking = false;
  }

  // Demi's voice as an MP3, straight from the function (the client library
  // would read it as text).
  static Future<Uint8List> _cloud(String schoolId, String text, String mood) async {
    final token = db.auth.currentSession?.accessToken;
    if (token == null) throw 'signed_out';
    final client = HttpClient();
    try {
      final req = await client.postUrl(Uri.parse('$supabaseUrl/functions/v1/voice'));
      req.headers
        ..set('Authorization', 'Bearer $token')
        ..set('apikey', supabaseKey)
        ..contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({'school_id': schoolId, 'text': text, 'mood': mood, 'voice': 'demi'})));
      final res = await req.close();
      final bytes = await consolidateHttpClientResponseBytes(res);
      if (res.statusCode != 200 || bytes.isEmpty || res.headers.contentType?.subType == 'json') throw 'voice';
      return bytes;
    } finally {
      client.close();
    }
  }

  Future<void> dispose() => stop();
}

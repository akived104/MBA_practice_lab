import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../data/coach.dart';

/// Speech in and out for the voice coach. Recognition runs in the browser
/// or on the device; audio is never stored or sent to the coach server,
/// only the transcript.
abstract class VoiceIO {
  /// Whether speech recognition works here (Chrome, Edge, Safari, Android
  /// and iOS do; Firefox does not).
  Future<bool> init();

  /// Starts listening. [onWords] gets the transcript so far.
  Future<void> listen(void Function(String words, bool done) onWords);

  /// Stops listening and returns how the answer was spoken.
  Future<SpokenAnswer?> stop();

  bool get listening;

  Future<void> speak(String text, {String? speaker});
  Future<void> silence();
}

VoiceIO Function() voiceFactory = DeviceVoice.new;

/// Strips Markdown and works out which board member is speaking.
({String text, String? speaker}) speakable(String text) {
  final plain = text
      .replaceAll(RegExp(r'[*_`#>]+'), '')
      .replaceAll(RegExp(r'\[(.*?)\]\(.*?\)'), r'$1')
      .replaceAll('₹', 'rupees ')
      .replaceAll(RegExp(r'\bCr\b'), 'crore')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final m = RegExp(r'\b(CFO|CMO|COO|CEO)\b').firstMatch(plain);
  return (text: plain, speaker: m?.group(1));
}

class DeviceVoice implements VoiceIO {
  final _stt = SpeechToText();
  final _tts = FlutterTts();
  bool? _ok;
  DateTime? _start;
  DateTime? _last;
  int _pauses = 0;
  String _words = '';

  @override
  Future<bool> init() async {
    if (_ok != null) return _ok!;
    try {
      _ok = await _stt.initialize();
      await _tts.awaitSpeakCompletion(true);
      await _tts.setSpeechRate(0.5);
    } catch (_) {
      _ok = false;
    }
    return _ok!;
  }

  @override
  bool get listening => _stt.isListening;

  @override
  Future<void> listen(void Function(String words, bool done) onWords) async {
    await silence();
    _start = DateTime.now();
    _last = _start;
    _pauses = 0;
    _words = '';
    await _stt.listen(
      onResult: (r) {
        final now = DateTime.now();
        if (r.recognizedWords != _words) {
          if (_words.isNotEmpty &&
              now.difference(_last!) > const Duration(seconds: 2)) {
            _pauses++;
          }
          _last = now;
          _words = r.recognizedWords;
        }
        onWords(_words, r.finalResult);
      },
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenFor: const Duration(minutes: 3),
        pauseFor: const Duration(seconds: 6),
        listenMode: ListenMode.dictation,
      ),
    );
  }

  @override
  Future<SpokenAnswer?> stop() async {
    if (_stt.isListening) await _stt.stop();
    if (_start == null || _words.trim().isEmpty) return null;
    final end = _last ?? DateTime.now();
    final a = SpokenAnswer(
      transcript: _words,
      seconds: end.difference(_start!).inMilliseconds / 1000,
      longPauses: _pauses,
    );
    _start = null;
    return a;
  }

  @override
  Future<void> speak(String text, {String? speaker}) async {
    try {
      await _tts.setPitch(switch (speaker) {
        'CFO' => 0.85,
        'CMO' => 1.15,
        'COO' => 0.95,
        'CEO' => 0.75,
        _ => 1.0,
      });
      await _tts.speak(text);
    } catch (_) {}
  }

  @override
  Future<void> silence() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:whisper_cpp_flutter_plus/whisper_cpp_flutter_plus.dart';

import 'services/api_config.dart';
import 'services/sms_repository.dart';
import 'services/voice_text_parser.dart';

enum _VoiceMode { online, offline }

class VoiceEntryPage extends StatefulWidget {
  const VoiceEntryPage({super.key});

  @override
  State<VoiceEntryPage> createState() => _VoiceEntryPageState();
}

class _VoiceEntryPageState extends State<VoiceEntryPage> {
  static const _model = WhisperModelCatalog.base;
  static const _maxOnlineRecording = Duration(seconds: 90);

  final _models = WhisperModelManager();
  final _transcriptController = TextEditingController();
  final _onlineRecorder = WhisperRecorder();
  final _onlinePcm = BytesBuilder(copy: false);
  StreamSubscription<RecordingChunk>? _onlineAudio;
  Completer<void>? _onlineDone;
  Timer? _capTimer;
  double _peak = 0;

  WhisperEngine? _engine;
  WhisperStreamTask? _recording;
  StreamSubscription<WhisperStreamUpdate>? _updates;

  _VoiceMode _mode = _VoiceMode.online;
  bool _loadingModel = false;
  bool _recordingNow = false;
  bool _offlineStopping = false;
  bool _onlineRecordingNow = false;
  bool _onlineTranscribing = false;
  bool _parsingVoice = false;
  double _downloadProgress = 0;
  String? _error;
  String? _status;

  @override
  void dispose() {
    _capTimer?.cancel();
    _updates?.cancel();
    unawaited(_onlineAudio?.cancel());
    unawaited(_onlineRecorder.stop());

    // Stop an in-progress offline recording before freeing the engine.
    final rec = _recording;
    final engine = _engine;
    unawaited(() async {
      try {
        await rec?.stop();
      } catch (_) {}
      engine?.dispose();
    }());

    _models.close();
    _transcriptController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- offline

  Future<void> _loadModel() async {
    setState(() {
      _loadingModel = true;
      _error = null;
      _downloadProgress = 0;
    });

    try {
      var model = await _models.findCatalogModel(_model);

      if (model == null) {
        await for (final progress in _models.downloadCatalogModel(_model)) {
          if (mounted) {
            setState(() => _downloadProgress = progress.fraction ?? 0);
          }
        }

        model = await _models.findCatalogModel(_model);
      }

      if (model == null) {
        throw StateError('The Whisper model was not installed.');
      }

      _engine = await WhisperEngine.load(model.path);
    } catch (error) {
      final message = error.toString();
      _error = message.contains('Failed host lookup')
          ? 'Could not connect to the speech model download server. Check your '
                'internet connection, then try again. If you are online, try '
                'another network or turn off VPN/private DNS temporarily.'
          : message;
    } finally {
      if (mounted) setState(() => _loadingModel = false);
    }
  }

  Future<void> _startRecording() async {
    if (_engine == null) return;

    try {
      setState(() {
        _error = null;
        _status = null;
      });

      if (!await _onlineRecorder.requestPermission()) {
        throw StateError('Microphone permission was not granted.');
      }

      final task = await _engine!.transcribeMicrophone(
        options: const TranscribeOptions(
          language: 'auto',
          // Whisper treats this as preceding text, not as an instruction,
          // so give it a short mixed Arabic/English sample instead.
          initialPrompt: 'مرحبا، سجل معاملة جديدة. Add a new transaction، المبلغ 250 جنيه.',
        ),
      );

      _recording = task;
      _updates = task.updates.listen((update) {
        if (mounted && update.text.trim().isNotEmpty) {
          _transcriptController.text = update.text;
        }
      });

      if (mounted) setState(() => _recordingNow = true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _stopRecording() async {
    final task = _recording;
    if (task == null || _offlineStopping) return;

    if (mounted) {
      setState(() {
        _offlineStopping = true;
        _status = 'Stopping and transcribing on device…';
        _error = null;
      });
    }

    try {
      final result = await task.stop();
      final finalText = result.confirmedText;
      if (finalText.trim().isNotEmpty) {
        // Only overwrite the streamed text when we actually have a final result.
        if (mounted) _transcriptController.text = finalText;
      } else if (_transcriptController.text.trim().isEmpty) {
        throw StateError(
          'No speech was recognized. Try speaking more clearly.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      await _updates?.cancel();
      _updates = null;
      _recording = null;
      if (mounted) {
        setState(() {
          _recordingNow = false;
          _offlineStopping = false;
          if (_error == null) _status = null;
        });
      }
    }
  }

  // ----------------------------------------------------------------- online

  Future<void> _startOnlineRecording() async {
    try {
      setState(() {
        _error = null;
        _status = null;
      });
      if (!await _onlineRecorder.requestPermission()) {
        throw StateError('Microphone permission was not granted.');
      }

      _onlinePcm.clear();
      _peak = 0;
      _onlineDone = Completer<void>();

      final stream = await _onlineRecorder.start(sampleRate: 16000);
      _onlineAudio = stream.listen(
        _appendPcm,
        onError: (Object error) {
          if (mounted) setState(() => _error = error.toString());
        },
        onDone: () {
          final done = _onlineDone;
          if (done != null && !done.isCompleted) done.complete();
        },
      );

      // Safety cap so the upload stays well under the API's file-size limit.
      _capTimer?.cancel();
      _capTimer = Timer(_maxOnlineRecording, () {
        if (mounted && _onlineRecordingNow) _stopAndTranscribeOnline();
      });

      if (mounted) setState(() => _onlineRecordingNow = true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _stopAndTranscribeOnline() async {
    if (!_onlineRecordingNow) return;
    _capTimer?.cancel();

    setState(() {
      _onlineRecordingNow = false;
      _onlineTranscribing = true;
      _error = null;
      _status = null;
    });

    try {
      await _onlineRecorder.stop();

      // Let any buffered chunks arrive before closing the subscription,
      // otherwise the end of the recording (or all of a short one) is lost.
      await _onlineDone?.future.timeout(
        const Duration(milliseconds: 800),
        onTimeout: () {},
      );
      await _onlineAudio?.cancel();
      _onlineAudio = null;

      final pcm = _onlinePcm.takeBytes();
      if (pcm.isEmpty) throw StateError('The audio recording was empty.');

      final seconds = pcm.length / 32000; // 16 kHz * 2 bytes
      final recInfo =
          'Recorded ${seconds.toStringAsFixed(1)}s · peak ${_peak.toStringAsFixed(2)}';

      if (_peak < 0.005) {
        if (mounted) setState(() => _status = recInfo);
        throw StateError(
          'The recording contains no sound. Check microphone permission, and '
          'if you are on an emulator enable its microphone input.',
        );
      }

      if (smsApiBaseUrl.isEmpty) {
        throw StateError(
          'Online transcription needs SMS_API_BASE_URL to point to your backend.',
        );
      }

      final response = await http
          .post(
            Uri.parse('$smsApiBaseUrl/api/voice/transcribe'),
            headers: const {'Content-Type': 'audio/wav'},
            body: _wavFile(pcm),
          )
          .timeout(const Duration(seconds: 130));

      // Decode as UTF-8 explicitly. `response.body` falls back to Latin-1 when
      // the server omits a charset, which corrupts Arabic text.
      final body = utf8.decode(response.bodyBytes, allowMalformed: true);
      Object? decoded;
      try {
        decoded = jsonDecode(body);
      } catch (_) {}

      if (mounted) {
        setState(
          () => _status = '$recInfo · server replied ${response.statusCode}',
        );
      }

      if (response.statusCode != 200) {
        final detail = decoded is Map ? decoded['detail'] : null;
        throw StateError(
          detail?.toString() ??
              'Online transcription failed (HTTP ${response.statusCode}).',
        );
      }

      final transcript = _extractTranscript(decoded, body);
      if (transcript.trim().isEmpty) {
        throw StateError(
          'No speech was recognized. Try speaking more clearly.',
        );
      }
      if (mounted) _transcriptController.text = transcript.trim();
    } catch (error) {
      final message = error is http.ClientException || error is TimeoutException
          ? 'Could not reach the transcription backend at $smsApiBaseUrl. '
                'This address may only work in the Android emulator. Set '
                'SMS_API_BASE_URL to an address reachable from this phone.'
          : error.toString();
      if (mounted) setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _onlineTranscribing = false);
    }
  }

  String _extractTranscript(Object? decoded, String rawBody) {
    if (decoded is Map) {
      for (final key in const ['text', 'transcript', 'transcription']) {
        final value = decoded[key];
        if (value is String && value.trim().isNotEmpty) return value;
      }
      return '';
    }
    if (decoded is String) return decoded;
    // Not JSON at all: treat a plain-text body as the transcript.
    return decoded == null ? rawBody : '';
  }

  void _appendPcm(RecordingChunk chunk) {
    final bytes = ByteData(chunk.samples.length * 2);
    for (var i = 0; i < chunk.samples.length; i++) {
      // Accept float samples (-1..1) or int16 samples.
      final num raw = chunk.samples[i];
      final double sample = raw is int ? raw / 32768.0 : raw.toDouble();
      final clamped = sample.clamp(-1.0, 1.0);
      final abs = clamped < 0 ? -clamped : clamped;
      if (abs > _peak) _peak = abs;
      final value = (clamped < 0 ? clamped * 32768 : clamped * 32767).round();
      bytes.setInt16(i * 2, value, Endian.little);
    }
    _onlinePcm.add(bytes.buffer.asUint8List());
  }

  Uint8List _wavFile(Uint8List pcm) {
    final wav = ByteData(44 + pcm.length);
    void writeText(int offset, String text) {
      for (var i = 0; i < text.length; i++) {
        wav.setUint8(offset + i, text.codeUnitAt(i));
      }
    }

    writeText(0, 'RIFF');
    wav.setUint32(4, 36 + pcm.length, Endian.little);
    writeText(8, 'WAVE');
    writeText(12, 'fmt ');
    wav.setUint32(16, 16, Endian.little);
    wav.setUint16(20, 1, Endian.little);
    wav.setUint16(22, 1, Endian.little);
    wav.setUint32(24, 16000, Endian.little);
    wav.setUint32(28, 32000, Endian.little);
    wav.setUint16(32, 2, Endian.little);
    wav.setUint16(34, 16, Endian.little);
    writeText(36, 'data');
    wav.setUint32(40, pcm.length, Endian.little);
    final out = wav.buffer.asUint8List();
    out.setRange(44, 44 + pcm.length, pcm);
    return out;
  }

  Future<void> _parseAndSaveTranscript() async {
    final text = _transcriptController.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'No transcript to parse.');
      return;
    }

    setState(() {
      _parsingVoice = true;
      _error = null;
      _status = null;
    });

    try {
      final tx = parseVoiceTextLocally(text);
      if (tx.amount == null || double.tryParse(tx.amount!) == null) {
        throw StateError('Could not detect a price in the transcript. Please include an amount.');
      }

      final now = DateTime.now().toIso8601String().split('T').first;
      await saveManualTransaction(
        amount: tx.amount!,
        category: tx.category,
        account: 'Voice',
        description: tx.description,
        hint: 'Parsed from voice input',
        date: now,
        currency: tx.currency,
        direction: tx.direction,
      );

      if (mounted) {
        setState(() => _status = 'Parsed and saved as ${tx.category} transaction.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _parsingVoice = false);
    }
  }

  // --------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final ready = _engine != null;

    return Scaffold(
      appBar: AppBar(title: const Text('Voice transaction entry')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Choose how to transcribe your voice note.'),
            const SizedBox(height: 16),

            SegmentedButton<_VoiceMode>(
              segments: const [
                ButtonSegment(
                  value: _VoiceMode.online,
                  icon: Icon(Icons.cloud_outlined),
                  label: Text('Online · OpenAI'),
                ),
                ButtonSegment(
                  value: _VoiceMode.offline,
                  icon: Icon(Icons.phone_android),
                  label: Text('Offline · on device'),
                ),
              ],
              selected: {_mode},
              onSelectionChanged:
                  (_loadingModel ||
                      _recordingNow ||
                      _offlineStopping ||
                      _onlineRecordingNow ||
                      _onlineTranscribing)
                  ? null
                  : (selection) => setState(() => _mode = selection.first),
            ),
            const SizedBox(height: 12),
            Text(
              _mode == _VoiceMode.online
                  ? 'Audio is sent to OpenAI through your app server for Arabic '
                        'or English transcription. Internet is required.\n'
                        'Backend: $smsApiBaseUrl'
                  : 'Audio stays on this device. Download the Whisper model once '
                        'to use offline transcription.',
            ),
            const SizedBox(height: 16),

            if (_mode == _VoiceMode.offline && _loadingModel) ...[
              LinearProgressIndicator(value: _downloadProgress),
              const SizedBox(height: 8),
              Text(
                'Downloading Arabic and English model (~148 MB): '
                '${(_downloadProgress * 100).round()}%',
              ),
            ],

            if (_mode == _VoiceMode.offline && !ready && !_loadingModel)
              FilledButton(
                onPressed: _loadModel,
                child: const Text('Download improved speech model (~148 MB)'),
              ),

            if (_mode == _VoiceMode.offline && ready)
              FilledButton.icon(
                onPressed: _offlineStopping
                    ? null
                    : (_recordingNow ? _stopRecording : _startRecording),
                icon: Icon(_recordingNow ? Icons.stop : Icons.mic),
                label: Text(
                  _offlineStopping
                      ? 'Transcribing on device…'
                      : (_recordingNow ? 'Stop recording' : 'Start recording'),
                ),
              ),

            if (_mode == _VoiceMode.online)
              FilledButton.icon(
                onPressed: _onlineTranscribing
                    ? null
                    : (_onlineRecordingNow
                          ? _stopAndTranscribeOnline
                          : _startOnlineRecording),
                icon: Icon(_onlineRecordingNow ? Icons.stop : Icons.mic),
                label: Text(
                  _onlineTranscribing
                      ? 'Sending audio to OpenAI…'
                      : (_onlineRecordingNow
                            ? 'Stop and transcribe'
                            : 'Start online recording'),
                ),
              ),

            const SizedBox(height: 16),
            TextField(
              controller: _transcriptController,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Transcript',
                hintText: 'Your recognized speech will appear here',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _parsingVoice ? null : _parseAndSaveTranscript,
              icon: const Icon(Icons.category_outlined),
              label: Text(_parsingVoice ? 'Parsing…' : 'Parse & save as transaction'),
            ),

            if (_status != null) ...[
              const SizedBox(height: 8),
              Text(
                _status!,
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],

            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
    );
  }
}

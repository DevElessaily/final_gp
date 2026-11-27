import 'package:avatar_glow/avatar_glow.dart';
import 'package:flutter/material.dart';
import 'package:highlight_text/highlight_text.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import 'l10n/generated/app_localizations.dart';
import 'services/sms_repository.dart';
import 'services/voice_text_parser.dart';

class SpeechScreen extends StatefulWidget {
  const SpeechScreen({super.key, required this.onLocaleChange, required this.currentLocale});
  final void Function(Locale?) onLocaleChange;
  final Locale? currentLocale;

  @override
  State<SpeechScreen> createState() => _SpeechScreenState();
}

class _SpeechScreenState extends State<SpeechScreen> {
  final Map<String, HighlightedWord> _highlights = {
    'flutter': HighlightedWord(
      onTap: () => debugPrint('flutter'),
      textStyle: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold),
    ),
    'voice': HighlightedWord(
      onTap: () => debugPrint('voice'),
      textStyle: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
    ),
  };

  late stt.SpeechToText _speech;
  bool _isListening = false;
  bool _parsingVoice = false;
  String _text = '';
  String _status = '';
  double _confidence = 1.0;

  @override
  void initState() {
    super.initState();
    _speech = stt.SpeechToText();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_text.isEmpty) _text = AppLocalizations.of(context)!.pressButton;
  }

  String? _speechLocaleId(BuildContext context) {
    final locale = widget.currentLocale ?? Localizations.localeOf(context);
    if (locale.languageCode == 'ar') return 'ar_SA';
    return locale.toLanguageTag().replaceAll('-', '_');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.confidence((_confidence * 100.0).toStringAsFixed(1))),
        actions: [
          PopupMenuButton<Locale?>(
            icon: const Icon(Icons.language),
            tooltip: l10n.language,
            onSelected: (locale) {
              widget.onLocaleChange(locale);
              setState(() => _text = '');
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: null, child: Text('System / النظام')),
              PopupMenuItem(value: Locale('en'), child: Text('English')),
              PopupMenuItem(value: Locale('ar'), child: Text('العربية')),
            ],
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: AvatarGlow(
        animate: _isListening,
        glowColor: Theme.of(context).primaryColor,
        glowRadiusFactor: 0.7,
        duration: const Duration(milliseconds: 2000),
        repeat: true,
        child: FloatingActionButton(
          onPressed: _listen,
          child: Icon(_isListening ? Icons.mic : Icons.mic_none),
        ),
      ),
      body: SingleChildScrollView(
        reverse: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(30.0, 30.0, 30.0, 150.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Text(_status, style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.secondary)),
                ),
              TextHighlight(
                text: _text.isEmpty ? l10n.pressButton : _text,
                words: _highlights,
                textStyle: const TextStyle(fontSize: 32.0, color: Colors.black, fontWeight: FontWeight.w400),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _parsingVoice ? null : _parseAndSaveTranscript,
                icon: const Icon(Icons.category_outlined),
                label: Text(_parsingVoice ? 'Parsing...' : 'Parse & save as transaction'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _listen() async {
    final l10n = AppLocalizations.of(context)!;
    final localeId = _speechLocaleId(context);
    if (!_isListening) {
      bool available = await _speech.initialize(
        onStatus: (val) {
          if (!mounted) return;
          setState(() => _status = val);
          if (val == 'done' || val == 'notListening') setState(() => _isListening = false);
        },
        onError: (val) {
          if (!mounted) return;
          setState(() {
            _status = l10n.errorPrefix(val.errorMsg);
            _isListening = false;
          });
        },
      );
      if (available) {
        setState(() {
          _isListening = true;
          _status = l10n.listening;
        });
        _speech.listen(
          listenOptions: stt.SpeechListenOptions(localeId: localeId),
          onResult: (val) => setState(() {
            _text = val.recognizedWords;
            if (val.hasConfidenceRating && val.confidence > 0) _confidence = val.confidence;
          }),
        );
      } else {
        setState(() => _status = l10n.speechNotAvailable);
      }
    } else {
      setState(() => _isListening = false);
      _speech.stop();
    }
  }

  Future<void> _parseAndSaveTranscript() async {
    final l10n = AppLocalizations.of(context)!;
    final text = _text.trim();
    if (text.isEmpty || text == l10n.pressButton) {
      setState(() => _status = 'No transcript to parse.');
      return;
    }

    setState(() {
      _parsingVoice = true;
      _status = 'Parsing transcript...';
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
      if (mounted) setState(() => _status = 'Parsed and saved as ${tx.category} transaction.');
    } catch (e) {
      if (mounted) setState(() => _status = e.toString());
    } finally {
      if (mounted) setState(() => _parsingVoice = false);
    }
  }
}

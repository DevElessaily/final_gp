import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;

import 'l10n/generated/app_localizations.dart';
import 'services/api_config.dart';
import 'services/incoming_sms_monitor.dart';
import 'nbe_home_page.dart';
import 'sms_import_page.dart' if (dart.library.html) 'sms_import_page_web.dart';
import 'speech_screen.dart';
import 'transactions_page.dart';
import 'voice_entry_page.dart' if (dart.library.html) 'voice_entry_page_web.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  Locale? _locale;

  void _setLocale(Locale? locale) => setState(() => _locale = locale);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      debugShowCheckedModeBanner: false,
      locale: _locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        primarySwatch: Colors.red,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: NbeHomePage(onLocaleChange: _setLocale, currentLocale: _locale),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onLocaleChange, required this.currentLocale});
  final void Function(Locale?) onLocaleChange;
  final Locale? currentLocale;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  String _backendStatus = '';

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(restoreSmsMonitoring());
    }
  }

  Future<void> _checkBackend() async {
    setState(() => _backendStatus = 'Checking...');
    try {
      final r = await http.get(Uri.parse('$smsApiBaseUrl/health')).timeout(const Duration(seconds: 5));
      setState(() => _backendStatus = '${r.statusCode}: ${r.body}');
    } catch (e) {
      setState(() => _backendStatus = 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          PopupMenuButton<Locale?>(
            icon: const Icon(Icons.language),
            tooltip: l10n.language,
            onSelected: widget.onLocaleChange,
            itemBuilder: (context) => const [
              PopupMenuItem(value: null, child: Text('System / النظام')),
              PopupMenuItem(value: Locale('en'), child: Text('English')),
              PopupMenuItem(value: Locale('ar'), child: Text('العربية')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Test Hub', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text('Backend: ${smsApiBaseUrl.isEmpty ? "(not set)" : smsApiBaseUrl}'),
                  const SizedBox(height: 4),
                  Text('Platform: ${defaultTargetPlatform.name}'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonal(onPressed: smsApiBaseUrl.isEmpty ? null : _checkBackend, child: const Text('Test backend /health')),
                      if (_backendStatus.isNotEmpty) Text(_backendStatus),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _FeatureCard(
            icon: Icons.mic,
            title: 'Device Speech (speech_to_text)',
            subtitle: 'Simple on-device/OS speech recognition. No backend required. Good for quick Arabic/English mic test.',
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => SpeechScreen(onLocaleChange: widget.onLocaleChange, currentLocale: widget.currentLocale),
            )),
          ),
          _FeatureCard(
            icon: Icons.record_voice_over,
            title: 'Advanced Voice (Whisper)',
            subtitle: 'Online: backend + OpenAI (needs credits). Offline: on-device Whisper model download/transcription.',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceEntryPage())),
          ),
          _FeatureCard(
            icon: Icons.sms,
            title: l10n.smsImport,
            subtitle: 'Scan inbox, monitor new SMS, parse via backend, review/clear pending transactions.',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsImportPage())),
          ),
          _FeatureCard(
            icon: Icons.receipt_long,
            title: 'Transactions',
            subtitle: 'View transactions saved locally on this phone (manual, voice, SMS parsed).',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TransactionsPage())),
          ),
        ],
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}



import 'package:flutter/material.dart';

class VoiceEntryPage extends StatelessWidget {
  const VoiceEntryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Advanced Voice Entry')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Advanced voice entry (Whisper) is available on Android/iOS only.'),
        ),
      ),
    );
  }
}

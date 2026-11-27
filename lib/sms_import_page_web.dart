import 'package:flutter/material.dart';

import 'l10n/generated/app_localizations.dart';

class SmsImportPage extends StatelessWidget {
  const SmsImportPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.smsImportTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l10n.smsWebOnly),
        ),
      ),
    );
  }
}

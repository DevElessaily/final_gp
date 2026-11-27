// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Flutter Voice';

  @override
  String confidence(String value) {
    return 'Confidence: $value%';
  }

  @override
  String get pressButton => 'Press the button and start speaking';

  @override
  String get listening => 'Listening...';

  @override
  String get speechNotAvailable =>
      'Speech recognition not available on this device.';

  @override
  String errorPrefix(String message) {
    return 'Error: $message';
  }

  @override
  String get smsImport => 'SMS Import';

  @override
  String get smsImportTitle => 'SMS Transaction Import';

  @override
  String get smsAndroidOnly =>
      'SMS scanning/monitoring is available on Android only.';

  @override
  String get scanLast => 'Scan last';

  @override
  String months(int count) {
    return '$count month(s)';
  }

  @override
  String get scanInbox => 'Scan inbox';

  @override
  String get monitorNewSms => 'Monitor new SMS';

  @override
  String get monitorNewSmsSubtitle => 'Parse incoming SMS in background';

  @override
  String get refreshPending => 'Refresh pending';

  @override
  String get clearPending => 'Clear pending';

  @override
  String pendingTransactions(int count) {
    return 'Pending transactions ($count)';
  }

  @override
  String get smsMonitoringNotEnabled =>
      'SMS monitoring was not enabled (permission or receiver issue).';

  @override
  String scannedSummary(int months, int candidates, int parsed, int failures) {
    return 'Scanned $months month(s): $candidates candidates, $parsed parsed, $failures failures.';
  }

  @override
  String get advancedVoiceEntry => 'Advanced voice entry';

  @override
  String get smsWebOnly => 'SMS import is available on Android only.';

  @override
  String get language => 'Language';

  @override
  String get addManualTransaction => 'Add manual transaction';

  @override
  String get price => 'Price';

  @override
  String get category => 'Category';

  @override
  String get account => 'Account';

  @override
  String get description => 'Description';

  @override
  String get hint => 'Hint';

  @override
  String get date => 'Date (YYYY-MM-DD)';

  @override
  String get required => 'Required';

  @override
  String get save => 'Save';

  @override
  String get cancel => 'Cancel';
}

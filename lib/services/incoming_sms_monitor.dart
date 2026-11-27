import 'dart:async';
import 'dart:ui';

import 'package:another_telephony/telephony.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sms_repository.dart';

const _monitoringKey = 'sms_monitoring_enabled';
const _receiverChannel = MethodChannel(
  'com.example.graduation_project/sms_receiver',
);
final _preferences = SharedPreferencesAsync();

final _transactionWords = RegExp(
  r'خصم|سحب|تحويل|إيداع|ايداع|شراء|دفع|استلام|'
  r'\b(debit|withdraw|purchase|transfer|charged|payment|deposit|credited|received)\b',
  caseSensitive: false,
);

bool _listenerStarted = false;

/// Called by Android when a new SMS arrives while the app is in background.
@pragma('vm:entry-point')
Future<void> incomingSmsBackgroundHandler(SmsMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await _processIncomingSms(message);
}

Future<void> _processIncomingSms(SmsMessage message) async {
  try {
    // The handler can still be invoked after the user disables monitoring.
    if (await _preferences.getBool(_monitoringKey) != true) return;

    final sender = message.address?.trim() ?? '';
    final text = message.body?.trim() ?? '';

    // Send likely transaction alerts only; don’t upload every SMS.
    if (sender.isEmpty || text.isEmpty || !_transactionWords.hasMatch(text)) {
      return;
    }

    await parseAndSaveSms(
      sender: sender,
      text: text,
      receivedAtMillis: message.date,
    );
  } catch (_) {
    // Don't log SMS text or sender. Production should queue failures for retry.
  }
}

/// Call this after the user chooses “Enable SMS monitoring”.
Future<bool> enableSmsMonitoring() async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;

  final telephony = Telephony.instance;
  final permissionGranted = await telephony.requestSmsPermissions;

  if (permissionGranted != true) return false;

  _registerListener(telephony);
  await _preferences.setBool(_monitoringKey, true);
  try {
    await _receiverChannel.invokeMethod<void>('setReceiverEnabled', {
      'enabled': true,
    });
  } catch (_) {
    await _preferences.setBool(_monitoringKey, false);
    return false;
  }
  return true;
}

void _registerListener(Telephony telephony) {
  if (_listenerStarted) return;
  telephony.listenIncomingSms(
    onNewMessage: (message) => unawaited(_processIncomingSms(message)),
    onBackgroundMessage: incomingSmsBackgroundHandler,
  );
  _listenerStarted = true;
}

Future<bool> restoreSmsMonitoring() async {
  if (defaultTargetPlatform != TargetPlatform.android ||
      await _preferences.getBool(_monitoringKey) != true) {
    return false;
  }

  try {
    final hasPermissions = await _receiverChannel.invokeMethod<bool>(
      'hasSmsPermissions',
    );
    if (hasPermissions != true) {
      await disableSmsMonitoring();
      return false;
    }
    _registerListener(Telephony.instance);
    await _receiverChannel.invokeMethod<void>('setReceiverEnabled', {
      'enabled': true,
    });
    return true;
  } catch (_) {
    await _preferences.setBool(_monitoringKey, false);
    return false;
  }
}

/// Call this after the user chooses “Disable SMS monitoring”.
Future<void> disableSmsMonitoring() async {
  await _preferences.setBool(_monitoringKey, false);
  if (defaultTargetPlatform == TargetPlatform.android) {
    await _receiverChannel.invokeMethod<void>('setReceiverEnabled', {
      'enabled': false,
    });
  }
}

Future<bool> isSmsMonitoringEnabled() async {
  return await _preferences.getBool(_monitoringKey) ?? false;
}

/// Read the latest parsed result when the app is open again.
Future<Map<String, dynamic>?> readLastDetectedTransaction() async {
  final pending = await readPendingSmsTransactions();
  if (pending.isEmpty) return null;
  return Map<String, dynamic>.from(pending.first['transaction'] as Map);
}

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';
import 'local_transaction_db.dart';

const _pendingTransactionsKey = 'pending_sms_transactions';
const _migratedToLocalDbKey = 'pending_sms_migrated_to_local_db';
final _preferences = SharedPreferencesAsync();
Future<void> _queueTail = Future<void>.value();
bool _migrationChecked = false;

Future<T> _withQueueLock<T>(Future<T> Function() action) async {
  final release = Completer<void>();
  final previous = _queueTail;
  _queueTail = release.future;
  await previous;
  try {
    return await action();
  } finally {
    release.complete();
  }
}

Future<void> _ensureMigratedToLocalDb() async {
  if (_migrationChecked) return;
  await _withQueueLock(() async {
    if (_migrationChecked) return;
    final migrated = await _preferences.getBool(_migratedToLocalDbKey) ?? false;
    if (!migrated) {
      final stored = await _preferences.getStringList(_pendingTransactionsKey) ?? [];
      for (final item in stored) {
        try {
          final record = Map<String, dynamic>.from(jsonDecode(item) as Map);
          await LocalTransactionDb.instance.upsertTransaction(record);
        } catch (_) {}
      }
      await _preferences.setBool(_migratedToLocalDbKey, true);
    }
    _migrationChecked = true;
  });
}

/// Parses a candidate SMS and keeps recognized results locally for review.
/// This does not create a ledger entry.
Future<Map<String, dynamic>?> parseAndSaveSms({
  required String sender,
  required String text,
  int? receivedAtMillis,
}) async {
  if (smsApiBaseUrl.isEmpty) {
    throw StateError('Set SMS_API_BASE_URL for release builds.');
  }
  final response = await http
      .post(
        Uri.parse('$smsApiBaseUrl/api/sms/parse'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'sender': sender, 'text': text}),
      )
      .timeout(const Duration(seconds: 12));

  if (response.statusCode != 200) {
    throw Exception('SMS parser returned HTTP ${response.statusCode}.');
  }

  final decoded = jsonDecode(response.body) as Map<String, dynamic>;
  final transaction = decoded['transaction'];
  if (transaction is! Map) return null;

  final parsed = Map<String, dynamic>.from(transaction);
  final receivedAt = receivedAtMillis == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(receivedAtMillis).toIso8601String();
  final id = [
    sender,
    receivedAtMillis ?? '',
    parsed['reference'] ?? '',
    parsed['amount'] ?? '',
    parsed['merchant'] ?? '',
  ].join('|');

  await _ensureMigratedToLocalDb();
  await _withQueueLock(() async {
    final existing = await LocalTransactionDb.instance.readPendingTransactions();
    final duplicate = existing.any((record) => record['id'] == id);
    if (!duplicate) {
      await LocalTransactionDb.instance.upsertTransaction({
        'id': id,
        'sender': sender,
        'received_at': receivedAt,
        'transaction': parsed,
        'status': 'pending_review',
      });
    }
  });

  return parsed;
}

Future<List<Map<String, dynamic>>> readPendingSmsTransactions() async {
  await _ensureMigratedToLocalDb();
  return LocalTransactionDb.instance.readPendingTransactions();
}

Future<void> clearPendingSmsTransactions() async {
  await _ensureMigratedToLocalDb();
  await LocalTransactionDb.instance.clearPendingTransactions();
  await _preferences.remove(_pendingTransactionsKey);
}

Future<void> saveManualTransaction({
  required String amount,
  required String category,
  required String account,
  required String description,
  required String hint,
  required String date,
  String currency = 'EGP',
  String direction = 'expense',
}) async {
  final now = DateTime.now();
  Map<String, dynamic> tx = <String, dynamic>{
    'amount': amount,
    'currency': currency,
    'direction': direction,
    'db_type': direction,
    'category': category,
    'account': account,
    'description': description,
    'hint': hint,
    'merchant': category,
    'reference': null,
    'confidence': 1.0,
    'balance': null,
    'account_last4': null,
    'ambiguous': false,
    'date': date,
    'source': 'manual',
  };

  String? apiError;
  if (smsApiBaseUrl.isNotEmpty) {
    try {
      final response = await http
          .post(
            Uri.parse('$smsApiBaseUrl/api/transactions'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'amount': double.tryParse(amount) ?? amount,
              'currency': currency,
              'direction': direction,
              'category': category,
              'account': account,
              'description': description,
              'hint': hint,
              'date': date,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        apiError = 'Backend returned HTTP ${response.statusCode}: ${response.body}';
      } else {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['transaction'] is Map) {
          tx = Map<String, dynamic>.from(decoded['transaction'] as Map);
        }
      }
    } catch (e) {
      apiError = e.toString();
    }
  }

  final id = 'manual|${now.millisecondsSinceEpoch}|${tx['amount'] ?? amount}|${tx['description'] ?? description}';
  await _ensureMigratedToLocalDb();
  await _withQueueLock(() async {
    await LocalTransactionDb.instance.upsertTransaction({
      'id': id,
      'sender': 'manual',
      'received_at': now.toIso8601String(),
      'transaction': tx,
      'status': apiError == null ? 'pending_review' : 'pending_review_local_only',
    });
  });

  if (apiError != null) {
    throw Exception('Saved locally, but backend sync failed: $apiError');
  }
}

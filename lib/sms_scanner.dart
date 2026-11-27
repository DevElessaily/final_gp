import 'dart:math' as math;

import 'package:another_telephony/telephony.dart';
import 'package:flutter/foundation.dart';

import 'services/sms_repository.dart';

class SmsScanner {
  final Telephony _telephony = Telephony.instance;

  static final RegExp _financialTerms = RegExp(
    r'خصم|سحب|تحويل|إيداع|ايداع|شراء|دفع|استلام|'
    r'\b(debit|withdraw|purchase|transfer|charged|payment|deposit|credited|received)\b',
    caseSensitive: false,
  );

  Future<SmsScanSummary> scanInbox({required int months}) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      throw UnsupportedError(
        'SMS inbox scanning is available on Android only.',
      );
    }
    if (![1, 3, 6].contains(months)) {
      throw ArgumentError.value(months, 'months', 'Choose 1, 3, or 6.');
    }

    final granted = await _telephony.requestSmsPermissions;
    if (granted != true) {
      throw Exception('SMS permission was not granted.');
    }

    final cutoff = _monthsBefore(DateTime.now(), months);
    final messages = await _telephony.getInboxSms(
      columns: [
        SmsColumn.ID,
        SmsColumn.ADDRESS,
        SmsColumn.BODY,
        SmsColumn.DATE,
      ],
      filter: SmsFilter.where(SmsColumn.DATE)
          .greaterThanOrEqualTo(cutoff.millisecondsSinceEpoch.toString())
          .and(SmsColumn.DATE)
          .lessThanOrEqualTo(DateTime.now().millisecondsSinceEpoch.toString()),
      sortOrder: [OrderBy(SmsColumn.DATE, sort: Sort.DESC)],
    );

    final candidates = messages
        .where((message) {
          final text = message.body?.trim() ?? '';
          return text.isNotEmpty && _financialTerms.hasMatch(text);
        })
        .toList(growable: false);
    final transactions = <Map<String, dynamic>>[];
    var failures = 0;

    // Bound parallel requests to avoid overwhelming the phone or backend.
    const batchSize = 4;
    for (var start = 0; start < candidates.length; start += batchSize) {
      final end = math.min(start + batchSize, candidates.length);
      final batch = candidates.sublist(start, end);
      final parsed = await Future.wait(
        batch.map((message) async {
          final sender = message.address?.trim() ?? '';
          final text = message.body?.trim() ?? '';
          if (sender.isEmpty || text.isEmpty) return null;

          try {
            final transaction = await parseAndSaveSms(
              sender: sender,
              text: text,
              receivedAtMillis: message.date,
            );
            if (transaction == null) return null;
            return <String, dynamic>{
              'sender': sender,
              'received_at_millis': message.date,
              'transaction': transaction,
            };
          } catch (_) {
            failures++;
            return null;
          }
        }),
      );
      transactions.addAll(parsed.whereType<Map<String, dynamic>>());
    }

    return SmsScanSummary(
      transactions: transactions,
      candidates: candidates.length,
      failures: failures,
    );
  }

  DateTime _monthsBefore(DateTime date, int months) {
    final monthIndex = date.year * 12 + date.month - 1 - months;
    final year = monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, math.min(date.day, lastDay));
  }
}

class SmsScanSummary {
  const SmsScanSummary({
    required this.transactions,
    required this.candidates,
    required this.failures,
  });

  final List<Map<String, dynamic>> transactions;
  final int candidates;
  final int failures;
}

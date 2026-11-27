import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'l10n/generated/app_localizations.dart';
import 'services/incoming_sms_monitor.dart';
import 'services/sms_repository.dart';
import 'sms_scanner.dart';
import 'voice_entry_page.dart';

class SmsImportPage extends StatefulWidget {
  const SmsImportPage({super.key});

  @override
  State<SmsImportPage> createState() => _SmsImportPageState();
}

class _SmsImportPageState extends State<SmsImportPage> {
  final _scanner = SmsScanner();

  bool _loading = false;
  bool _monitoringEnabled = false;
  int _months = 1;
  String? _error;
  String? _scanSummary;
  List<Map<String, dynamic>> _transactions = const [];

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSavedState());
  }

  Future<void> _loadSavedState() async {
    if (_isAndroid) await restoreSmsMonitoring();
    final enabled = _isAndroid && await isSmsMonitoringEnabled();
    final transactions = await readPendingSmsTransactions();
    if (!mounted) return;
    setState(() {
      _monitoringEnabled = enabled;
      _transactions = transactions;
    });
  }

  Future<void> _clearPending() async {
    await clearPendingSmsTransactions();
    if (!mounted) return;
    setState(() => _transactions = []);
  }

  Future<void> _addManualTransaction() async {
    final l10n = AppLocalizations.of(context)!;
    final priceCtrl = TextEditingController();
    final categoryCtrl = TextEditingController();
    final accountCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final hintCtrl = TextEditingController();
    final dateCtrl = TextEditingController(text: DateTime.now().toIso8601String().split('T').first);
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.addManualTransaction),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: l10n.price),
                  validator: (v) => (v == null || v.trim().isEmpty) ? l10n.required : null,
                ),
                TextFormField(
                  controller: categoryCtrl,
                  decoration: InputDecoration(labelText: l10n.category),
                  validator: (v) => (v == null || v.trim().isEmpty) ? l10n.required : null,
                ),
                TextFormField(
                  controller: accountCtrl,
                  decoration: InputDecoration(labelText: l10n.account),
                  validator: (v) => (v == null || v.trim().isEmpty) ? l10n.required : null,
                ),
                TextFormField(
                  controller: descCtrl,
                  decoration: InputDecoration(labelText: l10n.description),
                  validator: (v) => (v == null || v.trim().isEmpty) ? l10n.required : null,
                ),
                TextFormField(
                  controller: hintCtrl,
                  decoration: InputDecoration(labelText: l10n.hint),
                ),
                TextFormField(
                  controller: dateCtrl,
                  decoration: InputDecoration(labelText: l10n.date),
                  validator: (v) => (v == null || v.trim().isEmpty) ? l10n.required : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() != true) return;
              Navigator.pop(ctx, true);
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    );

    try {
      if (saved != true) return;
      setState(() {
        _loading = true;
        _error = null;
      });
      try {
        await saveManualTransaction(
          amount: priceCtrl.text.trim(),
          category: categoryCtrl.text.trim(),
          account: accountCtrl.text.trim(),
          description: descCtrl.text.trim(),
          hint: hintCtrl.text.trim(),
          date: dateCtrl.text.trim(),
        );
      } catch (e) {
        if (mounted) setState(() => _error = e.toString());
      }
      await _loadSavedState();
    } finally {
      if (mounted) setState(() => _loading = false);
      priceCtrl.dispose();
      categoryCtrl.dispose();
      accountCtrl.dispose();
      descCtrl.dispose();
      hintCtrl.dispose();
      dateCtrl.dispose();
    }
  }

  Future<void> _scanInbox() async {
    setState(() {
      _loading = true;
      _error = null;
      _scanSummary = null;
    });
    try {
      final summary = await _scanner.scanInbox(months: _months);
      final pending = await readPendingSmsTransactions();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _transactions = pending;
        _scanSummary = l10n.scannedSummary(_months, summary.candidates, summary.transactions.length, summary.failures);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleMonitoring(bool enabled) async {
    setState(() => _loading = true);
    try {
      bool ok = true;
      if (enabled) {
        ok = await enableSmsMonitoring();
      } else {
        await disableSmsMonitoring();
      }
      final actual = await isSmsMonitoringEnabled();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _monitoringEnabled = actual;
        if (enabled && ok != true) {
          _error = l10n.smsMonitoringNotEnabled;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.smsImportTitle),
        actions: [
          IconButton(
            tooltip: l10n.advancedVoiceEntry,
            icon: const Icon(Icons.mic),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const VoiceEntryPage()),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!_isAndroid)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(l10n.smsAndroidOnly),
              ),
            ),
          Row(
            children: [
              Text(l10n.scanLast),
              const SizedBox(width: 12),
              DropdownButton<int>(
                value: _months,
                items: [1, 3, 6]
                    .map((m) => DropdownMenuItem(value: m, child: Text(l10n.months(m))))
                    .toList(),
                onChanged: _loading ? null : (v) => setState(() => _months = v ?? 1),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _loading || !_isAndroid ? null : _scanInbox,
                child: Text(l10n.scanInbox),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.monitorNewSms),
            subtitle: Text(l10n.monitorNewSmsSubtitle),
            value: _monitoringEnabled,
            onChanged: _loading || !_isAndroid ? null : _toggleMonitoring,
          ),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonal(
                  onPressed: _loading ? null : _loadSavedState,
                  child: Text(l10n.refreshPending),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _loading || _transactions.isEmpty ? null : _clearPending,
                  child: Text(l10n.clearPending),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _loading ? null : _addManualTransaction,
            icon: const Icon(Icons.add),
            label: Text(l10n.addManualTransaction),
          ),
          if (_loading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          if (_scanSummary != null) ...[
            const SizedBox(height: 12),
            Text(_scanSummary!),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 16),
          Text(l10n.pendingTransactions(_transactions.length),
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final tx in _transactions)
            Card(
              child: ListTile(
                title: Text(_txTitle(tx)),
                subtitle: Text(_txSubtitle(tx)),
              ),
            ),
        ],
      ),
    );
  }

  String _txTitle(Map<String, dynamic> tx) {
    final t = tx['transaction'];
    if (t is Map) {
      final amount = t['amount'];
      final currency = t['currency'] ?? '';
      final merchant = t['merchant'] ?? t['description'] ?? t['type'] ?? 'Transaction';
      if (amount != null) return '$merchant · $amount $currency'.trim();
      return merchant.toString();
    }
    return tx['id']?.toString() ?? 'Transaction';
  }

  String _txSubtitle(Map<String, dynamic> tx) {
    final t = tx['transaction'];
    if (t is Map) {
      final date = t['date'] ?? t['timestamp'] ?? '';
      final category = t['category'] ?? '';
      final account = t['account'] ?? '';
      final hint = t['hint'] ?? '';
      final status = tx['status'] ?? '';
      return [date, category, account, hint, status]
          .where((e) => e.toString().isNotEmpty)
          .join(' · ');
    }
    return tx.toString();
  }
}

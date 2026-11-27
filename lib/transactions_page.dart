import 'package:flutter/material.dart';

import 'services/sms_repository.dart';

class TransactionsPage extends StatefulWidget {
  const TransactionsPage({super.key});

  @override
  State<TransactionsPage> createState() => _TransactionsPageState();
}

class _TransactionsPageState extends State<TransactionsPage> {
  bool _loading = true;
  List<Map<String, dynamic>> _transactions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await readPendingSmsTransactions();
    if (!mounted) return;
    setState(() {
      _transactions = items;
      _loading = false;
    });
  }

  Future<void> _clear() async {
    await clearPendingSmsTransactions();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transactions'),
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
          IconButton(onPressed: _transactions.isEmpty ? null : _clear, icon: const Icon(Icons.delete_outline)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _transactions.isEmpty
              ? const Center(child: Text('No saved transactions yet.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _transactions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final record = _transactions[index];
                    final tx = record['transaction'] is Map
                        ? Map<String, dynamic>.from(record['transaction'] as Map)
                        : <String, dynamic>{};
                    final amount = tx['amount']?.toString() ?? '';
                    final currency = tx['currency']?.toString() ?? '';
                    final category = tx['category']?.toString() ?? 'Other';
                    final account = tx['account']?.toString() ?? '';
                    final description = tx['description']?.toString() ?? '';
                    final hint = tx['hint']?.toString() ?? '';
                    final date = tx['date']?.toString() ?? record['received_at']?.toString() ?? '';
                    final status = record['status']?.toString() ?? '';
                    final direction = tx['direction']?.toString() ?? tx['db_type']?.toString() ?? '';
                    final title = [if (amount.isNotEmpty) '$amount $currency'.trim(), category].where((e) => e.isNotEmpty).join(' · ');
                    final subtitle = [description, account, date, direction, hint, status]
                        .where((e) => e.toString().trim().isNotEmpty)
                        .join('\n');
                    return Card(
                      child: ListTile(
                        leading: Icon(direction == 'income' || direction == 'deposit' || direction == 'credit' ? Icons.south_west : Icons.north_east),
                        title: Text(title.isEmpty ? 'Transaction' : title),
                        subtitle: Text(subtitle),
                        isThreeLine: true,
                      ),
                    );
                  },
                ),
    );
  }
}

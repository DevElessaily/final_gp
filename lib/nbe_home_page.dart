import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'add_manual_transaction_dialog.dart';
import 'categories_page.dart';
import 'services/api_config.dart';
import 'services/incoming_sms_monitor.dart';
import 'services/sms_repository.dart';
import 'sms_import_page.dart' if (dart.library.html) 'sms_import_page_web.dart';
import 'transactions_page.dart';
import 'voice_entry_page.dart' if (dart.library.html) 'voice_entry_page_web.dart';
import 'speech_screen.dart';

class NbeHomePage extends StatefulWidget {
  const NbeHomePage({super.key, required this.onLocaleChange, required this.currentLocale});
  final void Function(Locale?) onLocaleChange;
  final Locale? currentLocale;

  @override
  State<NbeHomePage> createState() => _NbeHomePageState();
}

class _NbeHomePageState extends State<NbeHomePage> {
  static const _green = Color(0xFF0B5D49);
  static const _accent = Color(0xFFE8BC4F);
  static const _bg = Color(0xFFF2F6F4);
  static const _text = Color(0xFF0F1B33);
  static const _muted = Color(0xFF566176);
  static const _border = Color(0xFFDCE6E2);

  int _navIndex = 0;
  bool _balanceVisible = true;
  List<Map<String, dynamic>> _transactions = const [];
  bool _loadingTx = true;

  @override
  void initState() {
    super.initState();
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(restoreSmsMonitoring());
    }
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    setState(() => _loadingTx = true);
    final items = await readPendingSmsTransactions();
    if (!mounted) return;
    setState(() {
      _transactions = items;
      _loadingTx = false;
    });
  }

  Future<void> _openAddMoney() async {
    final saved = await showAddManualTransactionDialog(context);
    if (saved && mounted) {
      await _loadTransactions();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Transaction saved')));
      }
    }
  }

  void _openScanReceipt() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const ScanReceiptPage()));
  }

  void _openVoice() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SpeechScreen(onLocaleChange: widget.onLocaleChange, currentLocale: widget.currentLocale),
      ),
    ).then((_) => _loadTransactions());
  }

  void _openTransactions() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const TransactionsPage()))
        .then((_) => _loadTransactions());
  }

  void _openPlaceholder(String title) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => _PlaceholderPage(title: title)));
  }

  void _showMoreMenu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.sms_outlined), title: const Text('SMS Import'), onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => const SmsImportPage())).then((_) => _loadTransactions()); }),
            ListTile(leading: const Icon(Icons.record_voice_over), title: const Text('Advanced Voice (Whisper)'), onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceEntryPage())).then((_) => _loadTransactions()); }),
            ListTile(leading: const Icon(Icons.receipt_long), title: const Text('Transactions'), onTap: () { Navigator.pop(ctx); _openTransactions(); }),
            ListTile(leading: const Icon(Icons.category_outlined), title: const Text('Categories'), onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => const CategoriesPage())); }),
            ListTile(leading: const Icon(Icons.health_and_safety_outlined), title: const Text('Backend health'), onTap: () { Navigator.pop(ctx); _checkBackend(); }),
            ListTile(leading: const Icon(Icons.language), title: const Text('Language / اللغة'), onTap: () { Navigator.pop(ctx); _showLanguageMenu(); }),
          ],
        ),
      ),
    );
  }

  Future<void> _checkBackend() async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Checking backend...')));
    try {
      final r = await http.get(Uri.parse('$smsApiBaseUrl/health')).timeout(const Duration(seconds: 5));
      messenger.showSnackBar(SnackBar(content: Text('Backend: ${r.statusCode} ${r.body}')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Backend error: $e')));
    }
  }

  void _showLanguageMenu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('System / النظام'), onTap: () { widget.onLocaleChange(null); Navigator.pop(ctx); }),
            ListTile(title: const Text('English'), onTap: () { widget.onLocaleChange(const Locale('en')); Navigator.pop(ctx); }),
            ListTile(title: const Text('العربية'), onTap: () { widget.onLocaleChange(const Locale('ar')); Navigator.pop(ctx); }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_navIndex) {
      0 => _buildHome(),
      1 => const _PlaceholderPage(title: 'Services', embedded: true),
      2 => const _PlaceholderPage(title: 'Transfers', embedded: true),
      3 => const _PlaceholderPage(title: 'Insights', embedded: true),
      _ => _buildHome(),
    };

    return Scaffold(
      backgroundColor: _bg,
      body: body,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _border)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 72,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _navItem(0, Icons.home_rounded, 'Home'),
                _navItem(1, Icons.grid_view_rounded, 'Services'),
                _navItem(2, Icons.swap_horiz_rounded, 'Transfers'),
                _navItem(3, Icons.trending_up_rounded, 'Insights'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    final selected = _navIndex == index;
    final color = selected ? _green : _muted;
    return InkWell(
      onTap: () => setState(() => _navIndex = index),
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 72,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildHome() {
    return RefreshIndicator(
      onRefresh: _loadTransactions,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _buildHeader(),
          _buildQuickActions(),
          _buildContactsCard(),
          _buildTransactionsCard(),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        color: _green,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -90, top: -90,
            child: IgnorePointer(child: CustomPaint(size: const Size(320, 320), painter: _CirclesPainter())),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: const Text('NBE', style: TextStyle(color: _green, fontWeight: FontWeight.w800, fontSize: 20, letterSpacing: 1)),
                      ),
                      const Spacer(),
                      _headerIcon(Icons.notifications_none_rounded, () => _openPlaceholder('Notifications')),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _openPlaceholder('Profile'),
                        child: Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white.withValues(alpha: .6), width: 1.5),
                          ),
                          alignment: Alignment.center,
                          child: const Text('MA', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  const Text('Available balance', style: TextStyle(fontSize: 13, color: Color(0xFFCDE5DC))),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _headerIcon(_balanceVisible ? Icons.visibility_outlined : Icons.visibility_off_outlined, () {
                        setState(() => _balanceVisible = !_balanceVisible);
                      }),
                      const SizedBox(width: 10),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: _balanceVisible ? 'EGP 5,690' : 'EGP ••••', style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700, letterSpacing: -1, color: Colors.white)),
                            if (_balanceVisible)
                              const TextSpan(text: '.96', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: .22), borderRadius: BorderRadius.circular(999)),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star_rounded, color: _accent, size: 16),
                        SizedBox(width: 8),
                        Text('40,590 pts', style: TextStyle(color: _accent, fontWeight: FontWeight.w600, fontSize: 15)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: ElevatedButton.icon(
                            onPressed: _openAddMoney,
                            icon: const Icon(Icons.add, size: 20),
                            label: const Text('Add money', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _accent, foregroundColor: const Color(0xFF073A2D),
                              elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _headerActionIcon(Icons.credit_card_outlined, 'Cards', () => _openPlaceholder('Cards')),
                      const SizedBox(width: 10),
                      _headerActionIcon(Icons.bar_chart_rounded, 'Spending stats', _openTransactions),
                      const SizedBox(width: 10),
                      _headerActionIcon(Icons.more_horiz, 'More', _showMoreMenu),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerIcon(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: Container(
        width: 44, height: 44,
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), shape: BoxShape.circle),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _headerActionIcon(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Container(
          width: 52, height: 52,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: .14), shape: BoxShape.circle),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: _quickAction(
              icon: Icons.document_scanner_outlined,
              title: 'Scan receipt',
              subtitle: 'Log an expense',
              onTap: _openScanReceipt,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _quickAction(
              icon: Icons.mic_none_rounded,
              title: 'Voice input',
              subtitle: 'Speak a command',
              onTap: _openVoice,
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickAction({required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: _green, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: _accent, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: _text)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: _muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContactsCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          Container(
            width: 44, height: 44,
            decoration: const BoxDecoration(color: Color(0xFFE1F0EA), shape: BoxShape.circle),
            child: const Icon(Icons.people_outline_rounded, color: _green, size: 22),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pay your contacts', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: _text)),
                SizedBox(height: 2),
                Text('Allow contacts access to send money fast.', style: TextStyle(fontSize: 12, color: _muted)),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ElevatedButton(
              onPressed: () => _openPlaceholder('Contacts'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF8A5A00), foregroundColor: Colors.white,
                elevation: 0, padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              ),
              child: const Text('Enable', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsCard() {
    final items = _transactions.take(3).toList();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          Row(
            children: [
              const Text('Transactions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, color: _text)),
              const Spacer(),
              InkWell(
                onTap: _openTransactions,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Text('See all', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _green)),
                ),
              ),
            ],
          ),
          if (_loadingTx)
            const Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())
          else if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text('No transactions yet.', style: TextStyle(color: _muted)),
            )
          else
            ...items.map(_txRow),
        ],
      ),
    );
  }

  Widget _txRow(Map<String, dynamic> record) {
    final tx = record['transaction'] is Map ? Map<String, dynamic>.from(record['transaction'] as Map) : <String, dynamic>{};
    final amount = tx['amount']?.toString() ?? '';
    final currency = tx['currency']?.toString() ?? 'EGP';
    final desc = tx['description']?.toString().trim();
    final category = tx['category']?.toString().trim();
    final title = (desc != null && desc.isNotEmpty) ? desc : (category != null && category.isNotEmpty ? category : 'Transaction');
    final date = tx['date']?.toString() ?? record['received_at']?.toString() ?? '';
    final direction = tx['direction']?.toString() ?? tx['db_type']?.toString() ?? '';
    final isIncome = direction == 'income' || direction == 'deposit' || direction == 'credit';
    final amountText = amount.isEmpty ? '' : '${isIncome ? '+ ' : ''}$currency $amount';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(color: isIncome ? const Color(0xFFE1F0EA) : const Color(0xFFFBE8C6), shape: BoxShape.circle),
            child: Icon(isIncome ? Icons.south_west_rounded : Icons.north_east_rounded,
                color: isIncome ? _green : const Color(0xFF8A5A00), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: _text), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(_formatDate(date), style: const TextStyle(fontSize: 12, color: _muted)),
              ],
            ),
          ),
          Text(amountText, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: isIncome ? const Color(0xFF0B6B3A) : _text)),
        ],
      ),
    );
  }

  String _formatDate(String raw) {
    if (raw.isEmpty) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'pm' : 'am';
    return '${months[dt.month - 1]} ${dt.day} ${dt.year}, $h:$m $ampm';
  }
}

class _CirclesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFE8BC4F).withValues(alpha: .25)
      ..strokeWidth = 1;
    final c = Offset(size.width / 2, size.height / 2);
    for (final r in [150.0, 110.0, 70.0]) {
      canvas.drawCircle(c, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.title, this.embedded = false});
  final String title;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final body = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.construction_rounded, size: 56, color: Color(0xFF566176)),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF0F1B33))),
          const SizedBox(height: 6),
          const Text('Coming soon', style: TextStyle(color: Color(0xFF566176))),
        ],
      ),
    );
    if (embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(title), backgroundColor: Colors.white, foregroundColor: const Color(0xFF0F1B33)),
      backgroundColor: const Color(0xFFF2F6F4),
      body: body,
    );
  }
}

class ScanReceiptPage extends StatelessWidget {
  const ScanReceiptPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F6F4),
      appBar: AppBar(
        title: const Text('Scan receipt'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F1B33),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 96, height: 96,
                decoration: BoxDecoration(color: const Color(0xFF0B5D49), borderRadius: BorderRadius.circular(24)),
                child: const Icon(Icons.document_scanner_outlined, color: Color(0xFFE8BC4F), size: 48),
              ),
              const SizedBox(height: 20),
              const Text('Scan receipt', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Color(0xFF0F1B33))),
              const SizedBox(height: 8),
              const Text('Receipt scanning will be implemented here. For now, this is a placeholder view.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF566176))),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Back'),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0B5D49)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class LocalTransactionDb {
  LocalTransactionDb._();
  static final LocalTransactionDb instance = LocalTransactionDb._();

  Database? _db;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) return existing;
    final db = await _open();
    _db = db;
    return db;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, 'transactions.db');
    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE transactions (
            id TEXT PRIMARY KEY,
            sender TEXT,
            received_at TEXT,
            transaction_json TEXT NOT NULL,
            status TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_transactions_created_at ON transactions(created_at DESC)');
      },
    );
  }

  Future<void> upsertTransaction(Map<String, dynamic> record) async {
    final db = await database;
    final tx = record['transaction'];
    await db.insert(
      'transactions',
      {
        'id': record['id']?.toString() ?? '',
        'sender': record['sender']?.toString(),
        'received_at': record['received_at']?.toString(),
        'transaction_json': jsonEncode(tx is Map ? tx : <String, dynamic>{}),
        'status': record['status']?.toString() ?? 'pending_review',
        'created_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> readPendingTransactions() async {
    final db = await database;
    final rows = await db.query('transactions', orderBy: 'created_at DESC, rowid DESC', limit: 100);
    return rows.map((r) {
      final txJson = r['transaction_json']?.toString() ?? '{}';
      dynamic tx;
      try {
        tx = jsonDecode(txJson);
      } catch (_) {
        tx = <String, dynamic>{};
      }
      return <String, dynamic>{
        'id': r['id'],
        'sender': r['sender'],
        'received_at': r['received_at'],
        'transaction': tx is Map ? Map<String, dynamic>.from(tx) : <String, dynamic>{},
        'status': r['status'],
      };
    }).toList(growable: false);
  }

  Future<void> clearPendingTransactions() async {
    final db = await database;
    await db.delete('transactions');
  }
}

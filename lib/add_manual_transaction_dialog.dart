import 'package:flutter/material.dart';

import 'categories_page.dart';
import 'l10n/generated/app_localizations.dart';
import 'services/sms_repository.dart';

Future<bool> showAddManualTransactionDialog(BuildContext context) async {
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
                readOnly: true,
                decoration: InputDecoration(labelText: l10n.category, suffixIcon: const Icon(Icons.arrow_drop_down)),
                onTap: () async {
                  final picked = await Navigator.of(ctx).push<String>(
                    MaterialPageRoute(builder: (_) => const CategoriesPage(picker: true)),
                  );
                  if (picked != null) categoryCtrl.text = picked;
                },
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

  if (saved != true) {
    _dispose(priceCtrl, categoryCtrl, accountCtrl, descCtrl, hintCtrl, dateCtrl);
    return false;
  }

  try {
    await saveManualTransaction(
      amount: priceCtrl.text.trim(),
      category: categoryCtrl.text.trim(),
      account: accountCtrl.text.trim(),
      description: descCtrl.text.trim(),
      hint: hintCtrl.text.trim(),
      date: dateCtrl.text.trim(),
    );
    return true;
  } finally {
    _dispose(priceCtrl, categoryCtrl, accountCtrl, descCtrl, hintCtrl, dateCtrl);
  }
}

void _dispose(
  TextEditingController a,
  TextEditingController b,
  TextEditingController c,
  TextEditingController d,
  TextEditingController e,
  TextEditingController f,
) {
  a.dispose();
  b.dispose();
  c.dispose();
  d.dispose();
  e.dispose();
  f.dispose();
}

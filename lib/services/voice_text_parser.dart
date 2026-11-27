class ParsedVoiceText {
  final String? amount;
  final String currency;
  final String direction;
  final String category;
  final String description;
  final double confidence;

  const ParsedVoiceText({
    required this.amount,
    required this.currency,
    required this.direction,
    required this.category,
    required this.description,
    required this.confidence,
  });
}

const _voiceCategories = <String, List<String>>{
  'Bills': ['bill', 'recharge', 'electric', 'gas', 'water', 'internet', 'فاتورة', 'شحن', 'كهرباء', 'غاز', 'مياه', 'انترنت', 'باقة'],
  'Food': ['food', 'restaurant', 'cafe', 'coffee', 'lunch', 'dinner', 'breakfast', 'pizza', 'burger', 'مطعم', 'كافيه', 'قهوة', 'غدا', 'عشا', 'فطار', 'أكل', 'اكل'],
  'Groceries': ['grocery', 'supermarket', 'market', 'carrefour', 'سوبرماركت', 'هايبر', 'ماركت', 'بقالة', 'كارفور'],
  'Transport': ['uber', 'careem', 'taxi', 'bus', 'metro', 'fuel', 'petrol', 'gasoline', 'مواصلات', 'تاكسي', 'اوبر', 'كريم', 'مترو', 'بنزين', 'وقود'],
  'Shopping': ['shop', 'store', 'mall', 'amazon', 'noon', 'clothes', 'تسوق', 'مول', 'امازون', 'نون', 'ملابس', 'شراء'],
  'Health': ['pharmacy', 'hospital', 'clinic', 'doctor', 'medicine', 'صيدلية', 'مستشفى', 'عيادة', 'دكتور', 'دواء'],
  'Entertainment': ['cinema', 'movie', 'netflix', 'game', 'spotify', 'سينما', 'فيلم', 'لعبة', 'ترفيه'],
  'Salary': ['salary', 'payroll', 'راتب', 'مرتب'],
  'Transfer': ['transfer', 'sent', 'received transfer', 'تحويل', 'حولت', 'استلمت تحويل'],
};

const _incomeWords = ['received', 'income', 'salary', 'deposit', 'credited', 'استلمت', 'قبضت', 'راتب', 'ايداع', 'دخل'];
const _expenseWords = ['spent', 'paid', 'bought', 'pay', 'purchase', 'expense', 'debited', 'اشتريت', 'دفعت', 'صرفت', 'خصم', 'مصروف'];

ParsedVoiceText parseVoiceTextLocally(String text) {
  final raw = text.trim();
  final lower = raw.toLowerCase();

  String? amount;
  final m = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(raw.replaceAll(',', ''));
  if (m != null) {
    final v = double.tryParse(m.group(1)!);
    if (v != null) amount = v.toString();
  }

  var currency = 'EGP';
  if (RegExp(r'\b(usd|dollar|\$)\b').hasMatch(lower) || raw.contains('دولار')) {
    currency = 'USD';
  } else if (RegExp(r'\b(sar|riyal)\b').hasMatch(lower) || raw.contains('ريال')) {
    currency = 'SAR';
  } else if (RegExp(r'\b(aed|dirham)\b').hasMatch(lower) || raw.contains('درهم')) {
    currency = 'AED';
  } else if (RegExp(r'\b(eur|euro|€)\b').hasMatch(lower)) {
    currency = 'EUR';
  }

  var direction = 'expense';
  if (_incomeWords.any((w) => lower.contains(w.toLowerCase()) || raw.contains(w))) direction = 'income';
  if (_expenseWords.any((w) => lower.contains(w.toLowerCase()) || raw.contains(w))) direction = 'expense';

  var category = 'Other';
  for (final entry in _voiceCategories.entries) {
    if (entry.value.any((w) => lower.contains(w.toLowerCase()) || raw.contains(w))) {
      category = entry.key;
      break;
    }
  }
  if (category == 'Salary') direction = 'income';

  return ParsedVoiceText(
    amount: amount,
    currency: currency,
    direction: direction,
    category: category,
    description: raw.length > 255 ? raw.substring(0, 255) : raw,
    confidence: amount != null ? 0.55 : 0.25,
  );
}

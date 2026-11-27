// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'صوت فلاتر';

  @override
  String confidence(String value) {
    return 'الثقة: $value%';
  }

  @override
  String get pressButton => 'اضغط على الزر وابدأ التحدث';

  @override
  String get listening => 'جارٍ الاستماع...';

  @override
  String get speechNotAvailable => 'التعرف على الكلام غير متاح على هذا الجهاز.';

  @override
  String errorPrefix(String message) {
    return 'خطأ: $message';
  }

  @override
  String get smsImport => 'استيراد الرسائل القصيرة';

  @override
  String get smsImportTitle => 'استيراد معاملات الرسائل القصيرة';

  @override
  String get smsAndroidOnly =>
      'مسح/مراقبة الرسائل القصيرة متاح على Android فقط.';

  @override
  String get scanLast => 'مسح آخر';

  @override
  String months(int count) {
    return '$count شهر/أشهر';
  }

  @override
  String get scanInbox => 'مسح صندوق الوارد';

  @override
  String get monitorNewSms => 'مراقبة الرسائل الجديدة';

  @override
  String get monitorNewSmsSubtitle =>
      'تحليل الرسائل القصيرة الواردة في الخلفية';

  @override
  String get refreshPending => 'تحديث المعلّق';

  @override
  String get clearPending => 'مسح المعلّق';

  @override
  String pendingTransactions(int count) {
    return 'المعاملات المعلّقة ($count)';
  }

  @override
  String get smsMonitoringNotEnabled =>
      'لم يتم تفعيل مراقبة الرسائل القصيرة (مشكلة في الإذن أو المستقبِل).';

  @override
  String scannedSummary(int months, int candidates, int parsed, int failures) {
    return 'تم مسح $months شهر/أشهر: $candidates مرشح، $parsed تم تحليلها، $failures فشل.';
  }

  @override
  String get advancedVoiceEntry => 'إدخال صوتي متقدم';

  @override
  String get smsWebOnly => 'استيراد الرسائل القصيرة متاح على Android فقط.';

  @override
  String get language => 'اللغة';

  @override
  String get addManualTransaction => 'إضافة معاملة يدوية';

  @override
  String get price => 'السعر';

  @override
  String get category => 'الفئة';

  @override
  String get account => 'الحساب';

  @override
  String get description => 'الوصف';

  @override
  String get hint => 'ملاحظة';

  @override
  String get date => 'التاريخ (YYYY-MM-DD)';

  @override
  String get required => 'مطلوب';

  @override
  String get save => 'حفظ';

  @override
  String get cancel => 'إلغاء';
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Flutter Voice'**
  String get appTitle;

  /// No description provided for @confidence.
  ///
  /// In en, this message translates to:
  /// **'Confidence: {value}%'**
  String confidence(String value);

  /// No description provided for @pressButton.
  ///
  /// In en, this message translates to:
  /// **'Press the button and start speaking'**
  String get pressButton;

  /// No description provided for @listening.
  ///
  /// In en, this message translates to:
  /// **'Listening...'**
  String get listening;

  /// No description provided for @speechNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Speech recognition not available on this device.'**
  String get speechNotAvailable;

  /// No description provided for @errorPrefix.
  ///
  /// In en, this message translates to:
  /// **'Error: {message}'**
  String errorPrefix(String message);

  /// No description provided for @smsImport.
  ///
  /// In en, this message translates to:
  /// **'SMS Import'**
  String get smsImport;

  /// No description provided for @smsImportTitle.
  ///
  /// In en, this message translates to:
  /// **'SMS Transaction Import'**
  String get smsImportTitle;

  /// No description provided for @smsAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'SMS scanning/monitoring is available on Android only.'**
  String get smsAndroidOnly;

  /// No description provided for @scanLast.
  ///
  /// In en, this message translates to:
  /// **'Scan last'**
  String get scanLast;

  /// No description provided for @months.
  ///
  /// In en, this message translates to:
  /// **'{count} month(s)'**
  String months(int count);

  /// No description provided for @scanInbox.
  ///
  /// In en, this message translates to:
  /// **'Scan inbox'**
  String get scanInbox;

  /// No description provided for @monitorNewSms.
  ///
  /// In en, this message translates to:
  /// **'Monitor new SMS'**
  String get monitorNewSms;

  /// No description provided for @monitorNewSmsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Parse incoming SMS in background'**
  String get monitorNewSmsSubtitle;

  /// No description provided for @refreshPending.
  ///
  /// In en, this message translates to:
  /// **'Refresh pending'**
  String get refreshPending;

  /// No description provided for @clearPending.
  ///
  /// In en, this message translates to:
  /// **'Clear pending'**
  String get clearPending;

  /// No description provided for @pendingTransactions.
  ///
  /// In en, this message translates to:
  /// **'Pending transactions ({count})'**
  String pendingTransactions(int count);

  /// No description provided for @smsMonitoringNotEnabled.
  ///
  /// In en, this message translates to:
  /// **'SMS monitoring was not enabled (permission or receiver issue).'**
  String get smsMonitoringNotEnabled;

  /// No description provided for @scannedSummary.
  ///
  /// In en, this message translates to:
  /// **'Scanned {months} month(s): {candidates} candidates, {parsed} parsed, {failures} failures.'**
  String scannedSummary(int months, int candidates, int parsed, int failures);

  /// No description provided for @advancedVoiceEntry.
  ///
  /// In en, this message translates to:
  /// **'Advanced voice entry'**
  String get advancedVoiceEntry;

  /// No description provided for @smsWebOnly.
  ///
  /// In en, this message translates to:
  /// **'SMS import is available on Android only.'**
  String get smsWebOnly;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @addManualTransaction.
  ///
  /// In en, this message translates to:
  /// **'Add manual transaction'**
  String get addManualTransaction;

  /// No description provided for @price.
  ///
  /// In en, this message translates to:
  /// **'Price'**
  String get price;

  /// No description provided for @category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get description;

  /// No description provided for @hint.
  ///
  /// In en, this message translates to:
  /// **'Hint'**
  String get hint;

  /// No description provided for @date.
  ///
  /// In en, this message translates to:
  /// **'Date (YYYY-MM-DD)'**
  String get date;

  /// No description provided for @required.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get required;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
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
/// import 'l10n/app_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'SKS MANAGEMENT'**
  String get appTitle;

  /// No description provided for @appSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Executive Contracting & Finance ERP'**
  String get appSubtitle;

  /// No description provided for @selectPortalHeading.
  ///
  /// In en, this message translates to:
  /// **'Select Access Portal'**
  String get selectPortalHeading;

  /// No description provided for @selectPortalHint.
  ///
  /// In en, this message translates to:
  /// **'Provisioned accounts only • No public sign-up'**
  String get selectPortalHint;

  /// No description provided for @slotPolicyNotice.
  ///
  /// In en, this message translates to:
  /// **'1 Active Mobile + 1 Desktop slot enforced'**
  String get slotPolicyNotice;

  /// No description provided for @portalOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner Portal'**
  String get portalOwner;

  /// No description provided for @portalOwnerSub.
  ///
  /// In en, this message translates to:
  /// **'Approvals, Equity & Period Lock'**
  String get portalOwnerSub;

  /// No description provided for @portalManager.
  ///
  /// In en, this message translates to:
  /// **'Manager Portal'**
  String get portalManager;

  /// No description provided for @portalManagerSub.
  ///
  /// In en, this message translates to:
  /// **'Daily Hishab & Site Operations'**
  String get portalManagerSub;

  /// No description provided for @portalStaff.
  ///
  /// In en, this message translates to:
  /// **'Staff Portal'**
  String get portalStaff;

  /// No description provided for @portalStaffSub.
  ///
  /// In en, this message translates to:
  /// **'Personal Earnings & Salary Slips'**
  String get portalStaffSub;

  /// No description provided for @portalAdmin.
  ///
  /// In en, this message translates to:
  /// **'Super Admin Control Center'**
  String get portalAdmin;

  /// No description provided for @portalAdminSub.
  ///
  /// In en, this message translates to:
  /// **'Web-Only Master Control • TOTP MFA Required'**
  String get portalAdminSub;

  /// No description provided for @workEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Work Email'**
  String get workEmailLabel;

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @signInAction.
  ///
  /// In en, this message translates to:
  /// **'Sign In'**
  String get signInAction;

  /// No description provided for @forgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot Password?'**
  String get forgotPassword;

  /// No description provided for @wrongPortalTitle.
  ///
  /// In en, this message translates to:
  /// **'Portal Access Mismatch'**
  String get wrongPortalTitle;

  /// No description provided for @wrongPortalBody.
  ///
  /// In en, this message translates to:
  /// **'Your account role does not match this portal. Please choose your authorized portal.'**
  String get wrongPortalBody;

  /// No description provided for @sessionDisplacedTitle.
  ///
  /// In en, this message translates to:
  /// **'Signed Out on This Device'**
  String get sessionDisplacedTitle;

  /// No description provided for @sessionDisplacedBody.
  ///
  /// In en, this message translates to:
  /// **'This ID signed in on another device in the same slot or was logged out by an administrator.'**
  String get sessionDisplacedBody;

  /// No description provided for @signInAgain.
  ///
  /// In en, this message translates to:
  /// **'Sign In Again'**
  String get signInAgain;

  /// No description provided for @useAndroidAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Use the Android App'**
  String get useAndroidAppTitle;

  /// No description provided for @useAndroidAppBody.
  ///
  /// In en, this message translates to:
  /// **'Mobile web access is blocked by policy to enforce the 1-Mobile + 1-Desktop device limit. Please open SKS MANAGEMENT on Android.'**
  String get useAndroidAppBody;

  /// No description provided for @mfaSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Authenticator Setup Required'**
  String get mfaSetupTitle;

  /// No description provided for @mfaSetupBody.
  ///
  /// In en, this message translates to:
  /// **'Scan this QR code in Google Authenticator or 1Password, then enter the 6-digit code to activate AAL2 access.'**
  String get mfaSetupBody;

  /// No description provided for @mfaVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-Factor Verification (AAL2)'**
  String get mfaVerifyTitle;

  /// No description provided for @mfaCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'6-Digit Authenticator Code'**
  String get mfaCodeLabel;

  /// No description provided for @verifyCodeAction.
  ///
  /// In en, this message translates to:
  /// **'Verify & Continue'**
  String get verifyCodeAction;

  /// No description provided for @syncLive.
  ///
  /// In en, this message translates to:
  /// **'Live • Synced'**
  String get syncLive;

  /// No description provided for @syncSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing...'**
  String get syncSyncing;

  /// No description provided for @syncOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get syncOffline;

  /// No description provided for @signOutAction.
  ///
  /// In en, this message translates to:
  /// **'Sign Out'**
  String get signOutAction;

  /// No description provided for @receivableTag.
  ///
  /// In en, this message translates to:
  /// **'+ পাওনা (Receivable)'**
  String get receivableTag;

  /// No description provided for @payableTag.
  ///
  /// In en, this message translates to:
  /// **'− দেনা (Payable)'**
  String get payableTag;

  /// No description provided for @adminDirectoryTitle.
  ///
  /// In en, this message translates to:
  /// **'User & Portal Directory'**
  String get adminDirectoryTitle;

  /// No description provided for @adminSessionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Live Device Sessions Monitor'**
  String get adminSessionsTitle;

  /// No description provided for @adminCreateUser.
  ///
  /// In en, this message translates to:
  /// **'+ Create User'**
  String get adminCreateUser;

  /// No description provided for @adminForceLogout.
  ///
  /// In en, this message translates to:
  /// **'Force Logout'**
  String get adminForceLogout;

  /// No description provided for @adminSuspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get adminSuspend;

  /// No description provided for @adminActivate.
  ///
  /// In en, this message translates to:
  /// **'Activate'**
  String get adminActivate;

  /// No description provided for @adminResetPassword.
  ///
  /// In en, this message translates to:
  /// **'Reset Password'**
  String get adminResetPassword;

  /// No description provided for @navOverview.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get navOverview;

  /// No description provided for @navOwners.
  ///
  /// In en, this message translates to:
  /// **'Owners'**
  String get navOwners;

  /// No description provided for @navManagers.
  ///
  /// In en, this message translates to:
  /// **'Managers'**
  String get navManagers;

  /// No description provided for @navStaff.
  ///
  /// In en, this message translates to:
  /// **'Staff / Employees'**
  String get navStaff;

  /// No description provided for @navWorkIncome.
  ///
  /// In en, this message translates to:
  /// **'Our Works & Income'**
  String get navWorkIncome;

  /// No description provided for @navWorkExpenses.
  ///
  /// In en, this message translates to:
  /// **'Work Expenses & Investments'**
  String get navWorkExpenses;

  /// No description provided for @navWallets.
  ///
  /// In en, this message translates to:
  /// **'Wallets & Cash'**
  String get navWallets;

  /// No description provided for @navPayroll.
  ///
  /// In en, this message translates to:
  /// **'Payroll & Drawings'**
  String get navPayroll;

  /// No description provided for @navNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get navNotifications;

  /// No description provided for @navAudit.
  ///
  /// In en, this message translates to:
  /// **'Reports & Audit'**
  String get navAudit;

  /// No description provided for @navSessions.
  ///
  /// In en, this message translates to:
  /// **'Active Device Sessions'**
  String get navSessions;

  /// No description provided for @navUsers.
  ///
  /// In en, this message translates to:
  /// **'User & Role Directory'**
  String get navUsers;

  /// No description provided for @panelOwner.
  ///
  /// In en, this message translates to:
  /// **'Owner Panel'**
  String get panelOwner;

  /// No description provided for @panelManager.
  ///
  /// In en, this message translates to:
  /// **'Manager Panel'**
  String get panelManager;

  /// No description provided for @panelStaff.
  ///
  /// In en, this message translates to:
  /// **'Staff Panel'**
  String get panelStaff;

  /// No description provided for @pendingSalaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Pending Salary'**
  String get pendingSalaryLabel;

  /// No description provided for @paidSalaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Paid Salary'**
  String get paidSalaryLabel;

  /// No description provided for @phaseNoticeBody.
  ///
  /// In en, this message translates to:
  /// **'TallyKhata Work Bites & Automated Payroll active.'**
  String get phaseNoticeBody;

  /// No description provided for @languageSwitch.
  ///
  /// In en, this message translates to:
  /// **'EN / বাংলা'**
  String get languageSwitch;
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
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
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

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'SKS MANAGEMENT';

  @override
  String get appSubtitle => 'Executive Contracting & Finance ERP';

  @override
  String get selectPortalHeading => 'Select Access Portal';

  @override
  String get selectPortalHint =>
      'Provisioned accounts only • No public sign-up';

  @override
  String get slotPolicyNotice => '1 Active Mobile + 1 Desktop slot enforced';

  @override
  String get portalOwner => 'Owner Portal';

  @override
  String get portalOwnerSub => 'Approvals, Equity & Period Lock';

  @override
  String get portalManager => 'Manager Portal';

  @override
  String get portalManagerSub => 'Daily Hishab & Site Operations';

  @override
  String get portalStaff => 'Staff Portal';

  @override
  String get portalStaffSub => 'Personal Earnings & Salary Slips';

  @override
  String get portalAdmin => 'Super Admin Control Center';

  @override
  String get portalAdminSub => 'Web-Only Master Control • TOTP MFA Required';

  @override
  String get workEmailLabel => 'Work Email';

  @override
  String get passwordLabel => 'Password';

  @override
  String get signInAction => 'Sign In';

  @override
  String get forgotPassword => 'Forgot Password?';

  @override
  String get wrongPortalTitle => 'Portal Access Mismatch';

  @override
  String get wrongPortalBody =>
      'Your account role does not match this portal. Please choose your authorized portal.';

  @override
  String get sessionDisplacedTitle => 'Signed Out on This Device';

  @override
  String get sessionDisplacedBody =>
      'This ID signed in on another device in the same slot or was logged out by an administrator.';

  @override
  String get signInAgain => 'Sign In Again';

  @override
  String get useAndroidAppTitle => 'Use the Android App';

  @override
  String get useAndroidAppBody =>
      'Mobile web access is blocked by policy to enforce the 1-Mobile + 1-Desktop device limit. Please open SKS MANAGEMENT on Android.';

  @override
  String get mfaSetupTitle => 'Authenticator Setup Required';

  @override
  String get mfaSetupBody =>
      'Scan this QR code in Google Authenticator or 1Password, then enter the 6-digit code to activate AAL2 access.';

  @override
  String get mfaVerifyTitle => 'Two-Factor Verification (AAL2)';

  @override
  String get mfaCodeLabel => '6-Digit Authenticator Code';

  @override
  String get verifyCodeAction => 'Verify & Continue';

  @override
  String get syncLive => 'Live • Synced';

  @override
  String get syncSyncing => 'Syncing...';

  @override
  String get syncOffline => 'Offline';

  @override
  String get signOutAction => 'Sign Out';

  @override
  String get receivableTag => '+ পাওনা (Receivable)';

  @override
  String get payableTag => '− দেনা (Payable)';

  @override
  String get adminDirectoryTitle => 'User & Portal Directory';

  @override
  String get adminSessionsTitle => 'Live Device Sessions Monitor';

  @override
  String get adminCreateUser => '+ Create User';

  @override
  String get adminForceLogout => 'Force Logout';

  @override
  String get adminSuspend => 'Suspend';

  @override
  String get adminActivate => 'Activate';

  @override
  String get adminResetPassword => 'Reset Password';

  @override
  String get navOverview => 'Dashboard';

  @override
  String get navOwners => 'Owners';

  @override
  String get navManagers => 'Managers';

  @override
  String get navStaff => 'Staff / Employees';

  @override
  String get navWorkIncome => 'Our Works & Income';

  @override
  String get navWorkExpenses => 'Work Expenses & Investments';

  @override
  String get navWallets => 'Wallets & Cash';

  @override
  String get navPayroll => 'Payroll & Drawings';

  @override
  String get navNotifications => 'Notifications';

  @override
  String get navAudit => 'Reports & Audit';

  @override
  String get navSessions => 'Active Device Sessions';

  @override
  String get navUsers => 'User & Role Directory';

  @override
  String get panelOwner => 'Owner Panel';

  @override
  String get panelManager => 'Manager Panel';

  @override
  String get panelStaff => 'Staff Panel';

  @override
  String get pendingSalaryLabel => 'Pending Salary';

  @override
  String get paidSalaryLabel => 'Paid Salary';

  @override
  String get phaseNoticeBody =>
      'TallyKhata Work Bites & Automated Payroll active.';

  @override
  String get languageSwitch => 'EN / বাংলা';
}

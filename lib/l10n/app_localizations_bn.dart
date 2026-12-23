// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bengali Bangla (`bn`).
class AppLocalizationsBn extends AppLocalizations {
  AppLocalizationsBn([String locale = 'bn']) : super(locale);

  @override
  String get appTitle => 'SKS MANAGEMENT';

  @override
  String get appSubtitle => 'এক্সিকিউটিভ কনট্র্যাক্টিং ও ফাইন্যান্স ইআরপি';

  @override
  String get selectPortalHeading => 'অ্যাক্সেস পোর্টাল নির্বাচন করুন';

  @override
  String get selectPortalHint =>
      'শুধুমাত্র অ্যাডমিন-প্রোভিশনড অ্যাকাউন্ট • পাবলিক সাইন-আপ নেই';

  @override
  String get slotPolicyNotice =>
      'একসাথে সর্বোচ্চ ১টি মোবাইল + ১টি ডেস্কটপ সেশন অনুমোদিত';

  @override
  String get portalOwner => 'মালিক পোর্টাল (Owner)';

  @override
  String get portalOwnerSub => 'অনুমোদন, ইক্যুইটি ও পিরিয়ড লক';

  @override
  String get portalManager => 'ম্যানেজার পোর্টাল (Manager)';

  @override
  String get portalManagerSub => 'দৈনিক হিসাব ও সাইট অপারেশন';

  @override
  String get portalStaff => 'স্টাফ পোর্টাল (Staff)';

  @override
  String get portalStaffSub => 'ব্যক্তিগত আয় ও বেতন স্লিপ';

  @override
  String get portalAdmin => 'সুপার অ্যাডমিন কন্ট্রোল সেন্টার';

  @override
  String get portalAdminSub => 'শুধুমাত্র ওয়েব কন্ট্রোল • TOTP MFA আবশ্যক';

  @override
  String get workEmailLabel => 'ওয়ার্ক ইমেইল';

  @override
  String get passwordLabel => 'পাসওয়ার্ড';

  @override
  String get signInAction => 'সাইন ইন করুন';

  @override
  String get forgotPassword => 'পাসওয়ার্ড ভুলে গেছেন?';

  @override
  String get wrongPortalTitle => 'ভুল পোর্টাল নির্বাচিত';

  @override
  String get wrongPortalBody =>
      'আপনার অ্যাকাউন্টের রোল এই পোর্টালের সাথে মেলে না। অনুগ্রহ করে সঠিক পোর্টালে লগইন করুন।';

  @override
  String get sessionDisplacedTitle => 'এই ডিভাইস থেকে লগআউট হয়েছে';

  @override
  String get sessionDisplacedBody =>
      'এই আইডি অন্য একটি ডিভাইসে লগইন হয়েছে অথবা অ্যাডমিন সেশন বাতিল করেছেন।';

  @override
  String get signInAgain => 'আবার লগইন করুন';

  @override
  String get useAndroidAppTitle => 'অ্যান্ড্রয়েড অ্যাপ ব্যবহার করুন';

  @override
  String get useAndroidAppBody =>
      '১-মোবাইল + ১-ডেস্কটপ নীতিমালা বজায় রাখতে মোবাইল ব্রাউজার থেকে ওয়েব অ্যাক্সেস বন্ধ রাখা হয়েছে। অনুগ্রহ করে Android অ্যাপ ওপেন করুন।';

  @override
  String get mfaSetupTitle => 'অথেনটিকেটর সেটআপ আবশ্যক';

  @override
  String get mfaSetupBody =>
      'Google Authenticator অ্যাপ দিয়ে QR কোড স্ক্যান করে ৬-সংখ্যার কোড দিন।';

  @override
  String get mfaVerifyTitle => 'টু-ফ্যাক্টর যাচাইকরণ (AAL2)';

  @override
  String get mfaCodeLabel => '৬-সংখ্যার অথেনটিকেটর কোড';

  @override
  String get verifyCodeAction => 'যাচাই করে প্রবেশ করুন';

  @override
  String get syncLive => 'লাইভ • সিংকড';

  @override
  String get syncSyncing => 'সিংক হচ্ছে...';

  @override
  String get syncOffline => 'অফলাইন';

  @override
  String get signOutAction => 'লগআউট';

  @override
  String get receivableTag => '+ পাওনা (Receivable)';

  @override
  String get payableTag => '− দেনা (Payable)';

  @override
  String get adminDirectoryTitle => 'ইউজার ও পোর্টাল ডিরেক্টরি';

  @override
  String get adminSessionsTitle => 'লাইভ ডিভাইস সেশন মনিটর';

  @override
  String get adminCreateUser => '+ নতুন ইউজার';

  @override
  String get adminForceLogout => 'ফোর্স লগআউট';

  @override
  String get adminSuspend => 'সাসপেন্ড';

  @override
  String get adminActivate => 'অ্যাক্টিভেট';

  @override
  String get adminResetPassword => 'পাসওয়ার্ড রিসেট';

  @override
  String get navOverview => 'ড্যাশবোর্ড';

  @override
  String get navOwners => 'ওনার';

  @override
  String get navManagers => 'ম্যানেজার';

  @override
  String get navStaff => 'স্টাফ / এমপ্লয়ি';

  @override
  String get navWorkIncome => 'আমাদের কাজ ও ইনকাম';

  @override
  String get navWorkExpenses => 'কাজে ব্যয় ও ইনভেস্ট';

  @override
  String get navWallets => 'ওয়ালেট ও ক্যাশ';

  @override
  String get navPayroll => 'বেতন ও উত্তোলন';

  @override
  String get navNotifications => 'নোটিফিকেশন';

  @override
  String get navAudit => 'রিপোর্ট ও অডিট';

  @override
  String get navSessions => 'সক্রিয় ডিভাইস সেশন';

  @override
  String get navUsers => 'ইউজার ও রোল ডিরেক্টরি';

  @override
  String get panelOwner => 'ওনার প্যানেল';

  @override
  String get panelManager => 'ম্যানেজার প্যানেল';

  @override
  String get panelStaff => 'স্টাফ প্যানেল';

  @override
  String get pendingSalaryLabel => 'পেন্ডিং বেতন';

  @override
  String get paidSalaryLabel => 'পরিশোধিত বেতন';

  @override
  String get phaseNoticeBody =>
      'ট্যালি-খাতা ওয়ার্ক বাইটস ও অটো বেতন সিস্টেম সক্রিয়।';

  @override
  String get languageSwitch => 'EN / বাংলা';
}

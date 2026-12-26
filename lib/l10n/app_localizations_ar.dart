// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'متتبع النشاط والتعلم';

  @override
  String get navHome => 'الرئيسية';

  @override
  String get navActivities => 'الأنشطة والعادات';

  @override
  String get navLearning => 'التعلم';

  @override
  String get navGoals => 'الأهداف';

  @override
  String get navProjects => 'المشاريع والمهام';

  @override
  String get navCalendar => 'التقويم';

  @override
  String get navFocus => 'التركيز';

  @override
  String get navNotes => 'الملاحظات واليوميات';

  @override
  String get navNotifications => 'الإشعارات';

  @override
  String get navAnalytics => 'التحليلات والتقارير';

  @override
  String get navSearch => 'بحث';

  @override
  String get navSettings => 'الإعدادات';

  @override
  String get sidebarCollapseTooltip => 'طي الشريط الجانبي (Alt+B)';

  @override
  String get sidebarExpandTooltip => 'توسيع الشريط الجانبي (Alt+B)';

  @override
  String get sidebarExpandedAnnouncement => 'تم توسيع الشريط الجانبي';

  @override
  String get sidebarCollapsedAnnouncement => 'تم طي الشريط الجانبي';

  @override
  String navigatedToAnnouncement(String destination) {
    return 'تم الانتقال إلى $destination';
  }

  @override
  String get searchTooltip => 'بحث (Ctrl+K)';

  @override
  String get openMenuTooltip => 'فتح قائمة التنقل';

  @override
  String get moreNavLabel => 'المزيد';

  @override
  String get allDestinationsTitle => 'جميع الوجهات';

  @override
  String get offlineBannerMessage =>
      'الوضع دون اتصال نشط. تظل جميع مسارات العمل المحلية متاحة.';

  @override
  String get localOnlyLabel => 'محلي فقط';

  @override
  String get nonDurableBannerMessage =>
      'يستخدم المتصفح IndexedDB دون قفل OPFS دائم؛ يرجى إنشاء نسخ احتياطية مشفرة.';

  @override
  String get openDataManagementAction => 'إدارة البيانات';

  @override
  String get permissionDeniedBannerMessage =>
      'تم رفض الإذن المطلوب. البدائل اليدوية متاحة.';

  @override
  String get openSettingsAction => 'فتح الإعدادات';

  @override
  String get settingsTitle => 'الإعدادات والتشخيصات';

  @override
  String get settingsSubtitle =>
      'خصص المظهر واللغة وإمكانية الوصول والأمان وراجع التشخيصات المحلية.';

  @override
  String get themeAccessibilityHeader => 'المظهر وإمكانية الوصول';

  @override
  String get densityModeLabel => 'وضع الكثافة';

  @override
  String get accentPresetLabel => 'لون التمييز';

  @override
  String get languageRegionHeader => 'اللغة والمنطقة';

  @override
  String get languageRegionSubtitle =>
      'بدّل لغة الواجهة واتجاه RTL/LTR فورياً مع حفظ الإعداد محلياً.';

  @override
  String get localeSystemLabel => 'افتراضي النظام';

  @override
  String get localeEnglishLabel => 'English (LTR)';

  @override
  String get localeSpanishLabel => 'Español (LTR)';

  @override
  String get localeArabicLabel => 'العربية (RTL)';

  @override
  String localePreviewSample(String dateText, int count) {
    return 'التاريخ والعدد: $dateText · $count عناصر';
  }

  @override
  String get supportCardTitle => 'المساعدة والملاحظات والتشخيصات المنقحة';

  @override
  String get supportCardDescription =>
      'اقرأ الدليل المحلي وراجع ضمانات الخصوصية وصدّر حزمة تشخيص منقحة خالية من البيانات الشخصية.';

  @override
  String get openSupportAction => 'فتح المساعدة والتشخيصات';

  @override
  String get supportScreenTitle => 'المساعدة والخصوصية وتشخيصات الدعم';

  @override
  String get supportScreenSubtitle =>
      'مرجع سريع دون اتصال واختصارات لوحة المفاتيح والملخص القانوني وتصدير تشخيص منقح.';

  @override
  String get supportReturnToSettings => 'العودة إلى الإعدادات';

  @override
  String get supportQuickStartTitle => 'البدء السريع واختصارات الوصول';

  @override
  String get supportPrivacyTitle => 'ضمانات الخصوصية وملكية البيانات';

  @override
  String get supportDiagnosticsTitle => 'حزمة تشخيصات الدعم المنقحة';

  @override
  String get supportGenerateDiagnostics => 'تحديث التشخيصات';

  @override
  String get supportCopyDiagnostics => 'نسخ JSON';

  @override
  String get supportSaveDiagnostics => 'حفظ الحزمة (.json)';

  @override
  String get supportFeedbackTitle => 'الملاحظات والإبلاغ عن المشكلات';

  @override
  String get supportOpenIssuesButton => 'فتح صفحة المشكلات على GitHub';
}

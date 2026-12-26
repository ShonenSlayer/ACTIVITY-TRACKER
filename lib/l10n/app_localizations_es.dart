// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Rastreador de Actividad y Aprendizaje';

  @override
  String get navHome => 'Inicio';

  @override
  String get navActivities => 'Actividades y Hábitos';

  @override
  String get navLearning => 'Aprendizaje';

  @override
  String get navGoals => 'Metas';

  @override
  String get navProjects => 'Proyectos y Tareas';

  @override
  String get navCalendar => 'Calendario';

  @override
  String get navFocus => 'Enfoque';

  @override
  String get navNotes => 'Notas y Diario';

  @override
  String get navNotifications => 'Notificaciones';

  @override
  String get navAnalytics => 'Análisis e Informes';

  @override
  String get navSearch => 'Buscar';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get sidebarCollapseTooltip => 'Contraer barra lateral (Alt+B)';

  @override
  String get sidebarExpandTooltip => 'Expandir barra lateral (Alt+B)';

  @override
  String get sidebarExpandedAnnouncement => 'Barra lateral expandida';

  @override
  String get sidebarCollapsedAnnouncement => 'Barra lateral contraída';

  @override
  String navigatedToAnnouncement(String destination) {
    return 'Navegado a $destination';
  }

  @override
  String get searchTooltip => 'Buscar (Ctrl+K)';

  @override
  String get openMenuTooltip => 'Abrir menú de navegación';

  @override
  String get moreNavLabel => 'Más';

  @override
  String get allDestinationsTitle => 'Todos los Destinos';

  @override
  String get offlineBannerMessage =>
      'Modo sin conexión activo. Todos los flujos locales siguen disponibles.';

  @override
  String get localOnlyLabel => 'Solo local';

  @override
  String get nonDurableBannerMessage =>
      'El almacenamiento del navegador usa IndexedDB sin bloqueo OPFS persistente; realice copias cifradas.';

  @override
  String get openDataManagementAction => 'Gestión de Datos';

  @override
  String get permissionDeniedBannerMessage =>
      'Se denegó un permiso solicitado. Las alternativas manuales siguen disponibles.';

  @override
  String get openSettingsAction => 'Abrir Ajustes';

  @override
  String get settingsTitle => 'Ajustes y Diagnósticos';

  @override
  String get settingsSubtitle =>
      'Personalice la apariencia, idioma, accesibilidad, seguridad e inspeccione diagnósticos locales.';

  @override
  String get themeAccessibilityHeader => 'Tema y Accesibilidad';

  @override
  String get densityModeLabel => 'Modo de Densidad';

  @override
  String get accentPresetLabel => 'Color de Acento';

  @override
  String get languageRegionHeader => 'Idioma y Región';

  @override
  String get languageRegionSubtitle =>
      'Cambie el idioma y la dirección RTL/LTR al instante con persistencia local.';

  @override
  String get localeSystemLabel => 'Predeterminado del Sistema';

  @override
  String get localeEnglishLabel => 'English (LTR)';

  @override
  String get localeSpanishLabel => 'Español (LTR)';

  @override
  String get localeArabicLabel => 'العربية (RTL)';

  @override
  String localePreviewSample(String dateText, int count) {
    return 'Fecha y conteo: $dateText · $count elementos';
  }

  @override
  String get supportCardTitle => 'Ayuda, Comentarios y Diagnósticos Redactados';

  @override
  String get supportCardDescription =>
      'Consulte la guía sin conexión, revise garantías de privacidad, exporte diagnósticos sin PII o informe problemas.';

  @override
  String get openSupportAction => 'Abrir Ayuda y Diagnósticos';

  @override
  String get supportScreenTitle =>
      'Ayuda, Privacidad y Diagnósticos de Soporte';

  @override
  String get supportScreenSubtitle =>
      'Guía rápida sin conexión, atajos de teclado, licencias y exportación segura sin PII.';

  @override
  String get supportReturnToSettings => 'Volver a Ajustes';

  @override
  String get supportQuickStartTitle => 'Guía Rápida y Atajos de Accesibilidad';

  @override
  String get supportPrivacyTitle =>
      'Garantías de Privacidad y Propiedad de Datos';

  @override
  String get supportDiagnosticsTitle => 'Paquete de Diagnósticos Redactados';

  @override
  String get supportGenerateDiagnostics => 'Actualizar Diagnósticos';

  @override
  String get supportCopyDiagnostics => 'Copiar JSON';

  @override
  String get supportSaveDiagnostics => 'Guardar Paquete (.json)';

  @override
  String get supportFeedbackTitle => 'Comentarios e Informe de Errores';

  @override
  String get supportOpenIssuesButton => 'Abrir Incidencias en GitHub';
}

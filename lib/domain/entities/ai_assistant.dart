import 'dart:convert';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';

/// Provider modes supported by the optional Intelligent Assistant subsystem.
enum AiProviderKind {
  disabled('disabled', 'Disabled (Default)', false, false),
  offlineHeuristic(
    'offline_heuristic',
    'Offline Deterministic Helper (No LLM)',
    false,
    false,
  ),
  localHttp(
    'local_http',
    'Local OpenAI-Compatible Endpoint (Loopback)',
    false,
    true,
  ),
  externalOpenAiCompatible(
    'external_openai',
    'External OpenAI-Compatible API (Opt-In HTTPS)',
    true,
    true,
  );

  const AiProviderKind(
    this.wireValue,
    this.label,
    this.isExternal,
    this.usesNetworkTransport,
  );

  final String wireValue;
  final String label;
  final bool isExternal;
  final bool usesNetworkTransport;

  static AiProviderKind tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AiProviderKind.disabled;
  }
}

/// Application data categories evaluated by the granular AI context policy.
enum AiDataCategory {
  activityMetadata(
    'activity_metadata',
    'Activity names & metadata',
    true,
    false,
    false,
  ),
  activityHistory(
    'activity_history',
    'Activity completions & sessions',
    true,
    false,
    false,
  ),
  learningPaths(
    'learning_paths',
    'Learning spaces, paths & courses',
    true,
    false,
    false,
  ),
  learningSessions(
    'learning_sessions',
    'Study sessions & assessments',
    true,
    false,
    false,
  ),
  goalsAndProjects(
    'goals_projects',
    'Goals, milestones & projects',
    true,
    false,
    false,
  ),
  tasksAndSchedule(
    'tasks_schedule',
    'Tasks, deadlines & calendar agenda',
    true,
    false,
    false,
  ),
  focusHistory(
    'focus_history',
    'Focus sessions & routine summaries',
    true,
    false,
    false,
  ),
  analyticsSummaries(
    'analytics_summaries',
    'Deterministic analytics totals',
    true,
    false,
    false,
  ),
  privateNotes(
    'private_notes',
    'Private notes (excluded by default)',
    false,
    true,
    false,
  ),
  journalEntries(
    'journal_entries',
    'Daily journal (excluded by default)',
    false,
    true,
    false,
  ),
  attachments(
    'attachments',
    'Attachment metadata (excluded by default)',
    false,
    true,
    false,
  ),
  securityConfiguration(
    'security_configuration',
    'Credentials, keys & security settings (Never shared)',
    false,
    true,
    true,
  );

  const AiDataCategory(
    this.wireValue,
    this.label,
    this.defaultPermitted,
    this.isSensitivePrivate,
    this.neverExportable,
  );

  final String wireValue;
  final String label;
  final bool defaultPermitted;
  final bool isSensitivePrivate;
  final bool neverExportable;

  static AiDataCategory? tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return null;
  }

  static Set<AiDataCategory> defaultPermittedSet() => {
    for (final c in values)
      if (c.defaultPermitted && !c.neverExportable) c,
  };
}

/// Distinct, narrow capabilities exposed by the assistant pipeline.
enum AiCapability {
  naturalLanguageEntry(
    'natural_language_entry',
    'Natural-Language Draft Entry',
  ),
  planningAssistance('planning_assistance', 'Planning & Schedule Suggestions'),
  progressSummary('progress_summary', 'Authorized Progress Explanation'),
  searchAssistance('search_assistance', 'Natural-Language Search Query'),
  moduleContextHelp('module_context_help', 'Module Context Suggestion');

  const AiCapability(this.wireValue, this.label);
  final String wireValue;
  final String label;
}

/// Structured, review-required draft kinds emitted by validated AI outputs.
enum AiProposalKind {
  none('none', 'Response Only'),
  activityDraft('activity_draft', 'Proposed Activity'),
  taskDraft('task_draft', 'Proposed Task'),
  learningSessionDraft('learning_session_draft', 'Proposed Learning Session'),
  goalMilestoneDraft('goal_milestone_draft', 'Proposed Goal & Milestones'),
  focusSessionDraft('focus_session_draft', 'Proposed Focus Session'),
  planScheduleDraft('plan_schedule_draft', 'Suggested Plan Items'),
  searchQueryAssist('search_query_assist', 'Structured Search Parameters'),
  summaryOnly('summary_only', 'AI Interpretation Summary');

  const AiProposalKind(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static AiProposalKind tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AiProposalKind.none;
  }
}

enum AiProposalStatus {
  none('none'),
  pendingReview('pending_review'),
  applied('applied'),
  rejected('rejected');

  const AiProposalStatus(this.wireValue);
  final String wireValue;

  static AiProposalStatus tryParse(String? raw) {
    for (final v in values) {
      if (v.wireValue == raw) return v;
    }
    return AiProposalStatus.none;
  }
}

enum AiErrorKind {
  none,
  disabled,
  consentRequired,
  permissionDenied,
  rateLimited,
  timeout,
  cancelled,
  networkUnavailable,
  invalidEndpoint,
  invalidResponse,
  providerError,
}

final class AiModelInfo {
  const AiModelInfo({
    required this.id,
    required this.displayName,
    required this.providerKind,
    this.isFreeLocal = false,
    this.contextWindowTokens = 8192,
    this.supportsJsonOutput = true,
    this.hardwareOrCostNote = '',
  });

  final String id;
  final String displayName;
  final AiProviderKind providerKind;
  final bool isFreeLocal;
  final int contextWindowTokens;
  final bool supportsJsonOutput;
  final String hardwareOrCostNote;
}

final class AiProviderAvailability {
  const AiProviderAvailability({
    required this.providerKind,
    required this.available,
    required this.summary,
    this.models = const [],
    this.checkedAtUtcMs,
  });

  final AiProviderKind providerKind;
  final bool available;
  final String summary;
  final List<AiModelInfo> models;
  final int? checkedAtUtcMs;
}

/// Non-secret user preferences for the optional Intelligent Assistant.
/// API keys are strictly ephemeral in-memory and never stored here.
final class AiPreferencesConfig {
  const AiPreferencesConfig({
    required this.updatedAtUtcMs,
    this.assistantEnabled = false,
    this.providerKind = AiProviderKind.disabled,
    this.endpointUrl = 'http://127.0.0.1:11434/v1',
    this.modelId = 'deterministic-parser-v1',
    this.externalTransmissionConsented = false,
    this.permittedCategories = const {
      AiDataCategory.activityMetadata,
      AiDataCategory.activityHistory,
      AiDataCategory.learningPaths,
      AiDataCategory.learningSessions,
      AiDataCategory.goalsAndProjects,
      AiDataCategory.tasksAndSchedule,
      AiDataCategory.focusHistory,
      AiDataCategory.analyticsSummaries,
    },
    this.maxContextChars = 4000,
    this.maxRequestsPerHour = 20,
    this.requestTimeoutSeconds = 25,
    this.persistConversationHistory = false,
  });

  final bool assistantEnabled;
  final AiProviderKind providerKind;
  final String endpointUrl;
  final String modelId;
  final bool externalTransmissionConsented;
  final Set<AiDataCategory> permittedCategories;
  final int maxContextChars;
  final int maxRequestsPerHour;
  final int requestTimeoutSeconds;
  final bool persistConversationHistory;
  final int updatedAtUtcMs;

  AiPreferencesConfig copyWith({
    bool? assistantEnabled,
    AiProviderKind? providerKind,
    String? endpointUrl,
    String? modelId,
    bool? externalTransmissionConsented,
    Set<AiDataCategory>? permittedCategories,
    int? maxContextChars,
    int? maxRequestsPerHour,
    int? requestTimeoutSeconds,
    bool? persistConversationHistory,
    int? updatedAtUtcMs,
  }) {
    final rawCats = permittedCategories ?? this.permittedCategories;
    return AiPreferencesConfig(
      assistantEnabled: assistantEnabled ?? this.assistantEnabled,
      providerKind: providerKind ?? this.providerKind,
      endpointUrl: endpointUrl ?? this.endpointUrl,
      modelId: modelId ?? this.modelId,
      externalTransmissionConsented:
          externalTransmissionConsented ?? this.externalTransmissionConsented,
      permittedCategories: {
        for (final c in rawCats)
          if (!c.neverExportable) c,
      },
      maxContextChars: (maxContextChars ?? this.maxContextChars).clamp(
        500,
        12000,
      ),
      maxRequestsPerHour: (maxRequestsPerHour ?? this.maxRequestsPerHour).clamp(
        1,
        120,
      ),
      requestTimeoutSeconds:
          (requestTimeoutSeconds ?? this.requestTimeoutSeconds).clamp(5, 120),
      persistConversationHistory:
          persistConversationHistory ?? this.persistConversationHistory,
      updatedAtUtcMs: updatedAtUtcMs ?? this.updatedAtUtcMs,
    );
  }
}

/// Bounded, redacted preview of context assembled before provider dispatch.
final class AiContextEnvelope {
  const AiContextEnvelope({
    required this.includedCategories,
    required this.excludedCategories,
    required this.contextSummaryText,
    required this.estimatedCharCount,
  });

  final Set<AiDataCategory> includedCategories;
  final Set<AiDataCategory> excludedCategories;
  final String contextSummaryText;
  final int estimatedCharCount;

  bool get containsSensitivePrivateData =>
      includedCategories.any((c) => c.isSensitivePrivate);
}

/// Validated, structured draft produced from AI/parser output requiring explicit user review.
final class AiProposalDraft {
  const AiProposalDraft({
    required this.kind,
    required this.title,
    this.description = '',
    this.suggestedMinutes,
    this.suggestedLocalDate,
    this.suggestedSearchTerms = '',
    this.suggestedMilestones = const [],
    this.factualMetricsBasis = '',
    this.disclaimer = defaultDisclaimer,
  });

  static const String defaultDisclaimer =
      'AI-assisted suggestion only — review before applying. Not verified database facts or mastery proof.';

  final AiProposalKind kind;
  final String title;
  final String description;
  final int? suggestedMinutes;
  final String? suggestedLocalDate;
  final String suggestedSearchTerms;
  final List<String> suggestedMilestones;
  final String factualMetricsBasis;
  final String disclaimer;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': kind.wireValue,
    'title': title,
    if (description.isNotEmpty) 'description': description,
    if (suggestedMinutes != null) 'suggestedMinutes': suggestedMinutes,
    if (suggestedLocalDate != null) 'suggestedLocalDate': suggestedLocalDate,
    if (suggestedSearchTerms.isNotEmpty)
      'suggestedSearchTerms': suggestedSearchTerms,
    if (suggestedMilestones.isNotEmpty)
      'suggestedMilestones': suggestedMilestones,
    if (factualMetricsBasis.isNotEmpty)
      'factualMetricsBasis': factualMetricsBasis,
    'disclaimer': disclaimer,
  };

  factory AiProposalDraft.fromJson(Map<String, dynamic> json) {
    final milestonesRaw = json['suggestedMilestones'];
    final milestones = <String>[
      if (milestonesRaw is List)
        for (final m in milestonesRaw.take(8))
          if (m is String && m.trim().isNotEmpty) m.trim(),
    ];
    return AiProposalDraft(
      kind: AiProposalKind.tryParse(json['kind'] as String?),
      title: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      suggestedMinutes: (json['suggestedMinutes'] as num?)?.toInt(),
      suggestedLocalDate: (json['suggestedLocalDate'] as String?)?.trim(),
      suggestedSearchTerms: (json['suggestedSearchTerms'] as String? ?? '')
          .trim(),
      suggestedMilestones: milestones,
      factualMetricsBasis: (json['factualMetricsBasis'] as String? ?? '')
          .trim(),
      disclaimer: (json['disclaimer'] as String?)?.trim().isNotEmpty == true
          ? (json['disclaimer'] as String).trim()
          : defaultDisclaimer,
    );
  }
}

final class AiConversationRecord {
  const AiConversationRecord({
    required this.id,
    required this.title,
    required this.providerKind,
    required this.modelId,
    required this.createdAtUtcMs,
    required this.updatedAtUtcMs,
  });

  final String id;
  final String title;
  final AiProviderKind providerKind;
  final String modelId;
  final int createdAtUtcMs;
  final int updatedAtUtcMs;
}

final class AiMessageRecord {
  const AiMessageRecord({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.isAiGenerated,
    required this.createdAtUtcMs,
    this.proposal,
    this.proposalStatus = AiProposalStatus.none,
    this.latencyMs,
    this.promptTokens,
    this.completionTokens,
    this.errorMessage,
  });

  final String id;
  final String conversationId;
  final String role;
  final String content;
  final AiProposalDraft? proposal;
  final AiProposalStatus proposalStatus;
  final bool isAiGenerated;
  final int? latencyMs;
  final int? promptTokens;
  final int? completionTokens;
  final String? errorMessage;
  final int createdAtUtcMs;
}

/// Validates AI endpoints, permissions, untrusted context, and structured model outputs.
final class AiSecurityPolicy {
  const AiSecurityPolicy._();

  static final RegExp _unsafeExecPattern = RegExp(
    r'<\s*script|javascript\s*:|vbscript\s*:|on\w+\s*=|;\s*(drop|delete|alter|attach)\s+table|\beval\s*\(',
    caseSensitive: false,
  );
  static final RegExp _isoDatePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// Validates configured endpoint URL strictly by provider kind.
  /// Local HTTP is restricted to loopback hosts; external APIs require HTTPS.
  static void validateEndpoint(AiProviderKind kind, String rawUrl) {
    if (kind == AiProviderKind.disabled ||
        kind == AiProviderKind.offlineHeuristic) {
      return;
    }
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('\x00') ||
        trimmed.contains('\r') ||
        trimmed.contains('\n')) {
      throw const ValidationException(
        'AI endpoint URL must be non-empty and free of control characters.',
      );
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
      throw const ValidationException('Invalid AI endpoint URL format.');
    }
    final hostLower = uri.host.toLowerCase();
    if (kind == AiProviderKind.localHttp) {
      final isLoopback =
          hostLower == 'localhost' ||
          hostLower == '127.0.0.1' ||
          hostLower == '::1';
      if (!isLoopback) {
        throw const ValidationException(
          'Local endpoint mode only allows loopback hosts (127.0.0.1, localhost, or [::1]). '
          'Use External Opt-In mode with HTTPS for remote hosts.',
        );
      }
      if (uri.scheme != 'http' && uri.scheme != 'https') {
        throw const ValidationException(
          'Local AI endpoint must use http or https.',
        );
      }
      return;
    }
    if (kind == AiProviderKind.externalOpenAiCompatible) {
      if (uri.scheme != 'https') {
        throw const ValidationException(
          'External AI providers require HTTPS transport.',
        );
      }
    }
  }

  /// Validates an optional API key in memory cleanly without persisting it.
  static String? sanitizeEphemeralApiKey(String? rawKey) {
    if (rawKey == null) return null;
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.contains('\x00') ||
        trimmed.contains('\r') ||
        trimmed.contains('\n')) {
      throw const ValidationException(
        'API key contains invalid control characters.',
      );
    }
    return trimmed;
  }

  /// Enforces capability boundary & explicit external/sensitive transmission consent.
  static void assertDispatchAllowed({
    required AiPreferencesConfig prefs,
    required Set<AiDataCategory> requestedCategories,
    required bool perCallExternalConsentGranted,
    required bool perCallSensitiveConsentGranted,
  }) {
    if (!prefs.assistantEnabled ||
        prefs.providerKind == AiProviderKind.disabled) {
      throw const ValidationException(
        'Intelligent Assistant is currently disabled. Enable it in AI & Automation Settings to continue.',
      );
    }
    for (final cat in requestedCategories) {
      if (cat.neverExportable) {
        throw const ValidationException(
          'Security configuration, keys, and credentials are never accessible to the assistant.',
        );
      }
      if (!prefs.permittedCategories.contains(cat)) {
        throw ValidationException(
          'Context category "${cat.label}" is blocked by your privacy permissions.',
        );
      }
      if (cat.isSensitivePrivate && !perCallSensitiveConsentGranted) {
        throw ValidationException(
          'Explicit per-request confirmation is required before sharing "${cat.label}".',
        );
      }
    }
    if (prefs.providerKind.isExternal &&
        (!prefs.externalTransmissionConsented ||
            !perCallExternalConsentGranted)) {
      throw const ValidationException(
        'Explicit opt-in consent is required before sending authorized context to an external provider.',
      );
    }
    validateEndpoint(prefs.providerKind, prefs.endpointUrl);
  }

  /// Treats external/note context and prompt text as data, redacting secrets/paths
  /// and stripping prompt-override markers before bounding length.
  static AiContextEnvelope buildSafeContextEnvelope({
    required AiPreferencesConfig prefs,
    required Set<AiDataCategory> requestedCategories,
    required Map<AiDataCategory, String> rawSlices,
  }) {
    final included = <AiDataCategory>{};
    final excluded = <AiDataCategory>{};
    final buf = StringBuffer();

    for (final cat in AiDataCategory.values) {
      if (cat.neverExportable || !prefs.permittedCategories.contains(cat)) {
        excluded.add(cat);
        continue;
      }
      if (!requestedCategories.contains(cat)) {
        excluded.add(cat);
        continue;
      }
      final raw = rawSlices[cat]?.trim() ?? '';
      if (raw.isEmpty) continue;
      final redacted = SensitiveDataRedactor.redactText(
        raw,
        maxLength: prefs.maxContextChars,
      ).replaceAll('```', "'''").replaceAll('\x00', '');
      included.add(cat);
      buf.writeln('[${cat.wireValue} | UNTRUSTED_USER_DATA]');
      buf.writeln(redacted);
      buf.writeln();
    }

    var combined = buf.toString().trim();
    if (combined.length > prefs.maxContextChars) {
      combined =
          '${combined.substring(0, prefs.maxContextChars)}... [truncated]';
    }
    return AiContextEnvelope(
      includedCategories: included,
      excludedCategories: excluded,
      contextSummaryText: combined,
      estimatedCharCount: combined.length,
    );
  }

  /// Sanitizes and validates untrusted model/parser JSON or text output.
  /// Rejects scripts/SQL/code artifacts and clamps proposal fields to domain limits.
  static ({String messageText, AiProposalDraft? proposal})
  parseUntrustedResponse(
    String rawOutput, {
    required AiProposalKind fallbackKind,
    String factualBasisNote = '',
  }) {
    final cleanedRaw = SensitiveDataRedactor.redactText(
      rawOutput,
      maxLength: 8000,
    ).trim();
    if (cleanedRaw.isEmpty) {
      throw const ValidationException('Assistant returned an empty response.');
    }
    if (_unsafeExecPattern.hasMatch(cleanedRaw)) {
      throw const ValidationException(
        'Assistant response contained unsafe script/SQL directives and was blocked.',
      );
    }

    // Attempt fenced or raw JSON extraction first.
    final jsonCandidate = _extractJsonObject(cleanedRaw);
    if (jsonCandidate != null) {
      try {
        final decoded = jsonDecode(jsonCandidate);
        if (decoded is Map<String, dynamic>) {
          final reply =
              (decoded['reply'] as String? ??
                      decoded['summary'] as String? ??
                      decoded['explanation'] as String? ??
                      '')
                  .trim();
          final rawProposal = decoded['proposal'];
          AiProposalDraft? draft;
          if (rawProposal is Map<String, dynamic>) {
            draft = validateProposalDraft(
              AiProposalDraft.fromJson(rawProposal),
              fallbackBasis: factualBasisNote,
            );
          } else if (decoded['kind'] != null || decoded['title'] != null) {
            draft = validateProposalDraft(
              AiProposalDraft.fromJson(decoded),
              fallbackBasis: factualBasisNote,
            );
          }
          final finalReply = reply.isNotEmpty
              ? _sanitizePlainText(reply, maxLen: 4000)
              : (draft != null
                    ? 'Prepared draft: "${draft.title}". Review carefully before applying.'
                    : _sanitizePlainText(cleanedRaw, maxLen: 4000));
          return (messageText: finalReply, proposal: draft);
        }
      } catch (e) {
        if (e is ValidationException) rethrow;
        // Fall through to safe plain-text summary validation.
      }
    }

    final safeText = _sanitizePlainText(cleanedRaw, maxLen: 4000);
    return (
      messageText: safeText,
      proposal: fallbackKind == AiProposalKind.summaryOnly
          ? AiProposalDraft(
              kind: AiProposalKind.summaryOnly,
              title: 'AI Summary',
              description: safeText,
              factualMetricsBasis: factualBasisNote,
            )
          : null,
    );
  }

  static AiProposalDraft validateProposalDraft(
    AiProposalDraft raw, {
    String fallbackBasis = '',
  }) {
    final safeTitle = _sanitizePlainText(raw.title, maxLen: 180);
    if (raw.kind != AiProposalKind.none &&
        raw.kind != AiProposalKind.summaryOnly &&
        safeTitle.isEmpty) {
      throw const ValidationException(
        'Structured AI proposal must include a non-empty valid title.',
      );
    }
    final safeDesc = _sanitizePlainText(raw.description, maxLen: 1200);
    final safeMinutes = raw.suggestedMinutes?.clamp(1, 480);
    String? safeDate;
    if (raw.suggestedLocalDate != null && raw.suggestedLocalDate!.isNotEmpty) {
      if (_isoDatePattern.hasMatch(raw.suggestedLocalDate!)) {
        safeDate = raw.suggestedLocalDate!;
      }
    }
    final safeSearch = _sanitizePlainText(
      raw.suggestedSearchTerms,
      maxLen: 160,
    );
    final safeMilestones = [
      for (final m in raw.suggestedMilestones.take(8))
        if (_sanitizePlainText(m, maxLen: 140).isNotEmpty)
          _sanitizePlainText(m, maxLen: 140),
    ];
    return AiProposalDraft(
      kind: raw.kind,
      title: safeTitle.isEmpty ? 'AI Suggestion' : safeTitle,
      description: safeDesc,
      suggestedMinutes: safeMinutes,
      suggestedLocalDate: safeDate,
      suggestedSearchTerms: safeSearch,
      suggestedMilestones: safeMilestones,
      factualMetricsBasis: raw.factualMetricsBasis.isNotEmpty
          ? _sanitizePlainText(raw.factualMetricsBasis, maxLen: 400)
          : fallbackBasis,
    );
  }

  static String? _extractJsonObject(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    return text.substring(start, end + 1);
  }

  static String _sanitizePlainText(String text, {required int maxLen}) {
    final normalized = text.replaceAll('\x00', '').trim();
    if (_unsafeExecPattern.hasMatch(normalized)) {
      throw const ValidationException(
        'Blocked unsafe script/command pattern inside assistant output.',
      );
    }
    if (normalized.length <= maxLen) return normalized;
    return normalized.substring(0, maxLen).trim();
  }
}

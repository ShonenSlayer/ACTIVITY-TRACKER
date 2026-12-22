import 'dart:convert';

import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/ai_assistant.dart';

/// Cooperative cancellation token checked across async AI provider requests.
final class AiCancellationToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final cb in List<void Function()>.of(_listeners)) {
      cb();
    }
    _listeners.clear();
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }
}

/// Provider-neutral structured completion request.
final class AiCompletionRequest {
  const AiCompletionRequest({
    required this.capability,
    required this.userPrompt,
    required this.systemInstruction,
    required this.contextEnvelope,
    required this.modelId,
    required this.timeout,
    this.endpointUrl = '',
    this.ephemeralApiKey,
    this.cancellationToken,
  });

  final AiCapability capability;
  final String userPrompt;
  final String systemInstruction;
  final AiContextEnvelope contextEnvelope;
  final String modelId;
  final Duration timeout;
  final String endpointUrl;
  final String? ephemeralApiKey;
  final AiCancellationToken? cancellationToken;
}

/// Provider-neutral normalized response with error taxonomy and usage metadata.
final class AiCompletionResult {
  const AiCompletionResult({
    required this.success,
    required this.rawOutput,
    required this.providerKind,
    required this.modelId,
    required this.latencyMs,
    this.promptTokens,
    this.completionTokens,
    this.errorKind = AiErrorKind.none,
    this.errorMessage,
  });

  final bool success;
  final String rawOutput;
  final AiProviderKind providerKind;
  final String modelId;
  final int latencyMs;
  final int? promptTokens;
  final int? completionTokens;
  final AiErrorKind errorKind;
  final String? errorMessage;
}

/// Replaceable provider interface implemented by offline helpers, OpenAI-compatible HTTP endpoints, and test doubles.
abstract interface class AiProviderAdapter {
  AiProviderKind get kind;

  Future<AiProviderAvailability> checkAvailability({
    required String endpointUrl,
    String? ephemeralApiKey,
    Duration timeout = const Duration(seconds: 5),
  });

  Future<AiCompletionResult> complete(AiCompletionRequest request);
}

/// Built-in offline deterministic parser (no neural model or network required).
/// Produces structured draft JSON while honestly stating that it uses rules rather than neural LLM inference.
final class LocalHeuristicAiProvider implements AiProviderAdapter {
  const LocalHeuristicAiProvider();

  static const AiModelInfo defaultModel = AiModelInfo(
    id: 'deterministic-parser-v1',
    displayName: 'Offline Rule Parser (No LLM)',
    providerKind: AiProviderKind.offlineHeuristic,
    isFreeLocal: true,
    contextWindowTokens: 4000,
    supportsJsonOutput: true,
    hardwareOrCostNote: 'Free, zero-download deterministic parser. Does not perform neural language generation.',
  );

  @override
  AiProviderKind get kind => AiProviderKind.offlineHeuristic;

  @override
  Future<AiProviderAvailability> checkAvailability({
    required String endpointUrl,
    String? ephemeralApiKey,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    return const AiProviderAvailability(
      providerKind: AiProviderKind.offlineHeuristic,
      available: true,
      summary: 'Offline deterministic parser ready (no external network, API cost, or model download).',
      models: [defaultModel],
    );
  }

  @override
  Future<AiCompletionResult> complete(AiCompletionRequest request) async {
    if (request.cancellationToken?.isCancelled == true) {
      return const AiCompletionResult(
        success: false,
        rawOutput: '',
        providerKind: AiProviderKind.offlineHeuristic,
        modelId: 'deterministic-parser-v1',
        latencyMs: 0,
        errorKind: AiErrorKind.cancelled,
        errorMessage: 'Request cancelled by user.',
      );
    }

    final prompt = request.userPrompt.trim();
    final lower = prompt.toLowerCase();
    final mins = _extractMinutes(lower);
    final dateStr = _extractRelativeDate(lower);

    late final AiProposalDraft draft;
    late final String reply;

    if (request.capability == AiCapability.searchAssistance) {
      final cleanTerms = prompt
          .replaceAll(
            RegExp(
              r'\b(find|search|show|list|me|for|my|all)\b',
              caseSensitive: false,
            ),
            '',
          )
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      draft = AiProposalDraft(
        kind: AiProposalKind.searchQueryAssist,
        title: cleanTerms.isEmpty
            ? 'Search Suggestion'
            : 'Search "$cleanTerms"',
        suggestedSearchTerms: cleanTerms.isEmpty ? prompt : cleanTerms,
        description: 'Offline parser extracted structured keywords for Global Search (preserving Trash isolation).',
      );
      reply =
          'Parsed search keywords "${draft.suggestedSearchTerms}". Apply to run Global Search.';
    } else if (request.capability == AiCapability.progressSummary ||
        lower.contains('summary') ||
        lower.contains('progress') ||
        lower.contains('overview')) {
      final basis = request.contextEnvelope.contextSummaryText.isEmpty
          ? 'No authorized metrics were included in context permissions.'
          : request.contextEnvelope.contextSummaryText;
      draft = AiProposalDraft(
        kind: AiProposalKind.summaryOnly,
        title: 'Authorized Context Summary (Deterministic Helper)',
        description:
            'Summary reflects only verified authorized categories '
            '(${request.contextEnvelope.includedCategories.map((c) => c.label).join(', ')}). '
            'Private notes and mastery claims are never inferred automatically.',
        factualMetricsBasis: basis,
      );
      reply =
          'Summary prepared from authorized deterministic context:\n\n$basis';
    } else if (request.capability == AiCapability.planningAssistance ||
        lower.contains('plan') ||
        lower.contains('schedule')) {
      final topic = _stripLeadingCommand(prompt, [
        'plan',
        'schedule',
        'weekly plan',
        'daily plan',
        'create plan',
      ]);
      final planTitle = topic.isEmpty ? 'Focused Work Block' : topic;
      draft = AiProposalDraft(
        kind: AiProposalKind.planScheduleDraft,
        title: planTitle,
        description: 'Suggested planning draft based on your prompt. Existing events and deadlines were not modified.',
        suggestedMinutes: mins ?? 45,
        suggestedLocalDate: dateStr,
        suggestedMilestones: [
          'Review open tasks & deadlines before starting',
          'Complete focused work block ($planTitle)',
          'Verify progress & log actual completion',
        ],
      );
      reply =
          'Prepared planning draft "$planTitle" (${draft.suggestedMinutes}m${dateStr != null ? ' for $dateStr' : ''}). Review before adding to Tasks or Focus.';
    } else if (lower.startsWith('focus') || lower.contains('timer')) {
      final title = _stripLeadingCommand(prompt, [
        'focus',
        'start focus',
        'timer',
      ]);
      draft = AiProposalDraft(
        kind: AiProposalKind.focusSessionDraft,
        title: title.isEmpty ? 'Focused Study Block' : title,
        suggestedMinutes: mins ?? 25,
        description: 'Suggested Focus session duration — timer will start only if you apply.',
      );
      reply =
          'Drafted Focus session "${draft.title}" (${draft.suggestedMinutes}m).';
    } else if (lower.startsWith('learn') ||
        lower.startsWith('study') ||
        lower.startsWith('revise') ||
        lower.contains('lesson')) {
      final title = _stripLeadingCommand(prompt, [
        'learn',
        'study',
        'revise',
        'course',
        'lesson',
      ]);
      draft = AiProposalDraft(
        kind: AiProposalKind.learningSessionDraft,
        title: title.isEmpty ? 'Study Session' : title,
        suggestedMinutes: mins ?? 30,
        description: 'Suggested learning item draft (study duration never claims automatic mastery).',
      );
      reply =
          'Drafted Learning item "${draft.title}" (${draft.suggestedMinutes}m).';
    } else if (lower.startsWith('goal') || lower.contains('milestone')) {
      final title = _stripLeadingCommand(prompt, [
        'goal',
        'new goal',
        'milestone',
      ]);
      draft = AiProposalDraft(
        kind: AiProposalKind.goalMilestoneDraft,
        title: title.isEmpty ? 'Structured Personal Goal' : title,
        suggestedLocalDate: dateStr,
        suggestedMilestones: const [
          'Define measurable completion criteria',
          'Complete first foundational milestone',
          'Final verification checkpoint',
        ],
        description: 'Suggested qualitative goal & 3 initial milestones.',
      );
      reply = 'Drafted Goal "${draft.title}" with 3 reviewable milestones.';
    } else if (lower.startsWith('activity') || lower.startsWith('habit')) {
      final title = _stripLeadingCommand(prompt, ['activity', 'habit', 'log']);
      draft = AiProposalDraft(
        kind: AiProposalKind.activityDraft,
        title: title.isEmpty ? 'Daily Activity' : title,
        suggestedMinutes: mins ?? 20,
        description: 'Suggested activity definition (not marked completed automatically).',
      );
      reply = 'Drafted Activity "${draft.title}". Review before saving.';
    } else {
      final title = _stripLeadingCommand(prompt, [
        'task',
        'todo',
        'remind me to',
        'add task',
        'draft task',
      ]);
      draft = AiProposalDraft(
        kind: AiProposalKind.taskDraft,
        title: title.isEmpty ? prompt : title,
        suggestedMinutes: mins,
        suggestedLocalDate: dateStr,
        description: 'Suggested task draft — review fields before creating.',
      );
      reply =
          'Drafted Task "${draft.title}"${dateStr != null ? ' (due $dateStr)' : ''}.';
    }

    final payload = jsonEncode(<String, dynamic>{
      'reply': reply,
      'proposal': draft.toJson(),
    });
    return AiCompletionResult(
      success: true,
      rawOutput: payload,
      providerKind: AiProviderKind.offlineHeuristic,
      modelId: defaultModel.id,
      latencyMs: 1,
    );
  }

  static int? _extractMinutes(String lower) {
    final m = RegExp(r'(\d{1,3})\s*(?:min|mins|minute|minutes|m)\b')
        .firstMatch(lower);
    if (m != null) {
      return int.tryParse(m.group(1)!)?.clamp(1, 480);
    }
    final h = RegExp(r'(\d{1,2})\s*(?:hr|hrs|hour|hours|h)\b')
        .firstMatch(lower);
    if (h != null) {
      final hrs = int.tryParse(h.group(1)!);
      if (hrs != null) return (hrs * 60).clamp(1, 480);
    }
    return null;
  }

  static String? _extractRelativeDate(String lower) {
    final nowLocal = LocalDate.fromDateTime(DateTime.now());
    if (lower.contains('today')) {
      return nowLocal.toIsoDate();
    }
    if (lower.contains('tomorrow')) {
      return nowLocal.addDays(1).toIsoDate();
    }
    final iso = RegExp(r'\b(20\d{2}-\d{2}-\d{2})\b').firstMatch(lower);
    return iso?.group(1);
  }

  static String _stripLeadingCommand(String input, List<String> prefixes) {
    var result = input.trim();
    for (final p in prefixes) {
      final re = RegExp('^$p[:\\s-]+', caseSensitive: false);
      if (re.hasMatch(result)) {
        result = result.replaceFirst(re, '').trim();
        break;
      }
    }
    result = result
        .replaceAll(
          RegExp(
            r'\b\d{1,3}\s*(?:min|mins|minute|minutes|m|hr|hrs|hour|hours|h)\b',
            caseSensitive: false,
          ),
          '',
        )
        .replaceAll(RegExp(r'\b(today|tomorrow)\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\b20\d{2}-\d{2}-\d{2}\b'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return result;
  }
}

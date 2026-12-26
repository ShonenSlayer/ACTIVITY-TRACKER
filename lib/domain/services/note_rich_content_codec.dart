import 'dart:convert';
import 'dart:typed_data';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:activity_learning_tracker/core/identifiers/id_generator.dart';
import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/time/local_date.dart';
import 'package:activity_learning_tracker/domain/entities/note.dart';
import 'package:activity_learning_tracker/domain/services/document_export_codec.dart';

/// Metrics computed from note body text without external dependencies.
final class NoteTextStats {
  const NoteTextStats({
    required this.wordCount,
    required this.characterCount,
    required this.totalChecklistItems,
    required this.completedChecklistItems,
    required this.referencedNoteIds,
  });

  final int wordCount;
  final int characterCount;
  final int totalChecklistItems;
  final int completedChecklistItems;
  final List<String> referencedNoteIds;
}

/// Preview entry produced before committing an import of notes/journal entries.
final class NoteImportCandidate {
  const NoteImportCandidate({
    required this.note,
    required this.tagNames,
    required this.isDuplicateTitle,
    this.folderNameHint,
    this.collectionNameHint,
  });

  final Note note;
  final List<String> tagNames;
  final bool isDuplicateTitle;
  final String? folderNameHint;
  final String? collectionNameHint;
}

final class NoteImportPreview {
  const NoteImportPreview({
    required this.candidates,
    required this.warnings,
    required this.errors,
  });

  final List<NoteImportCandidate> candidates;
  final List<String> warnings;
  final List<String> errors;

  bool get hasErrors => errors.isNotEmpty;
}

enum NoteImportDuplicatePolicy { skipDuplicates, keepAsNewCopy }

/// Pure-Dart rich Markdown/plain-text formatter, HTML sanitizer, search snippet
/// extractor, and multi-format export/import codec.
abstract final class NoteRichContentCodec {
  static const int maxImportBytes = 4 * 1024 * 1024; // 4 MB safety bound

  static NoteTextStats computeStats(String body) {
    final trimmed = body.trim();
    final words = trimmed.isEmpty
        ? 0
        : trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    var totalChecklist = 0;
    var doneChecklist = 0;
    for (final line in body.split('\n')) {
      final t = line.trimLeft();
      if (t.startsWith('- [ ] ') || t.startsWith('* [ ] ')) {
        totalChecklist++;
      } else if (t.startsWith('- [x] ') ||
          t.startsWith('- [X] ') ||
          t.startsWith('* [x] ') ||
          t.startsWith('* [X] ')) {
        totalChecklist++;
        doneChecklist++;
      }
    }
    final wikiMatches = RegExp(r'\[\[([a-zA-Z0-9_-]{3,64})(?:\|[^\]]*)?\]\]')
        .allMatches(body);
    final linkedIds = {for (final m in wikiMatches) m.group(1)!}
        .toList(growable: false);

    return NoteTextStats(
      wordCount: words,
      characterCount: body.length,
      totalChecklistItems: totalChecklist,
      completedChecklistItems: doneChecklist,
      referencedNoteIds: linkedIds,
    );
  }

  /// Strips unsafe HTML tags (`<script>`, `<iframe>`, event handlers,
  /// `javascript:` / `vbscript:` / `data:text/html` URLs) and prevents
  /// entity-encoded tag reconstruction (`&lt;script&gt;` -> `<script>`).
  static String sanitizeRichContentToSafeMarkdown(String raw) {
    if (raw.contains('\u0000')) {
      throw const SecurityValidationException(
        'Content contains forbidden NUL control characters.',
      );
    }
    var clean = _stripDangerousMarkup(raw);
    clean = clean.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
    clean = clean.replaceAll(
      RegExp(r'</(p|div|li|h[1-6]|blockquote)>', caseSensitive: false),
      '\n',
    );
    clean = clean.replaceAll(RegExp(r'<[^>]+>'), '');
    clean = clean
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
    // Decode literal angle-bracket entities, then run a final defense-in-depth
    // sweep so obfuscated `&lt;script&gt;` payloads cannot survive decoding.
    clean = clean.replaceAll('&lt;', '<').replaceAll('&gt;', '>');
    clean = _stripDangerousMarkup(clean);
    return clean.replaceAll(
      RegExp(
        r'<\s*/?\s*(script|iframe|object|embed|svg|style|form|img|link|meta)\b[^>]*>?',
        caseSensitive: false,
      ),
      '',
    );
  }

  static String _stripDangerousMarkup(String input) {
    var clean = input;
    clean = clean.replaceAll(
      RegExp(
        r'<\s*(script|style|iframe|object|embed|svg|form)[^>]*>[\s\S]*?<\s*/\s*\1\s*>',
        caseSensitive: false,
      ),
      '',
    );
    clean = clean.replaceAll(
      RegExp(r'\bon[a-z]+\s*=\s*"[^"]*"', caseSensitive: false),
      '',
    );
    clean = clean.replaceAll(
      RegExp(r"\bon[a-z]+\s*=\s*'[^']*'", caseSensitive: false),
      '',
    );
    clean = clean.replaceAll(
      RegExp(r'\bon[a-z]+\s*=\s*[^\s>]*', caseSensitive: false),
      '',
    );
    clean = clean.replaceAll(
      RegExp(r'(?:java|vb)\s*script\s*:', caseSensitive: false),
      'blocked:',
    );
    clean = clean.replaceAll(
      RegExp(r'data\s*:\s*text\s*/\s*html', caseSensitive: false),
      'blocked:',
    );
    return clean;
  }

  /// Toggles checklist item at 0-based line index inside Markdown body cleanly.
  static String toggleChecklistAtLine(String body, int lineIndex) {
    final lines = body.split('\n');
    if (lineIndex < 0 || lineIndex >= lines.length) return body;
    final line = lines[lineIndex];
    if (line.contains('- [ ] ')) {
      lines[lineIndex] = line.replaceFirst('- [ ] ', '- [x] ');
    } else if (line.contains('- [x] ')) {
      lines[lineIndex] = line.replaceFirst('- [x] ', '- [ ] ');
    } else if (line.contains('- [X] ')) {
      lines[lineIndex] = line.replaceFirst('- [X] ', '- [ ] ');
    }
    return lines.join('\n');
  }

  /// Builds safe SQLite FTS5 query string preserving punctuation & Unicode safely.
  static String buildSafeFtsQuery(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final tokens = trimmed
        .split(RegExp(r'\s+'))
        .map((t) => t.replaceAll('"', '').trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty) return '';
    return tokens.map((t) => '"$t"*').join(' ');
  }

  /// Extracts a concise highlighted excerpt around matching terms.
  static String extractExcerpt(
    String body, {
    String query = '',
    int maxLen = 140,
  }) {
    final collapsed = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (collapsed.isEmpty) return '(Empty note)';
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return collapsed.length <= maxLen
          ? collapsed
          : '${collapsed.substring(0, maxLen)}...';
    }
    final firstTerm = q.split(RegExp(r'\s+')).first;
    final idx = collapsed.toLowerCase().indexOf(firstTerm);
    if (idx < 0) {
      return collapsed.length <= maxLen
          ? collapsed
          : '${collapsed.substring(0, maxLen)}...';
    }
    final start = (idx - 35).clamp(0, collapsed.length);
    final end = (start + maxLen).clamp(0, collapsed.length);
    final prefix = start > 0 ? '...' : '';
    final suffix = end < collapsed.length ? '...' : '';
    return '$prefix${collapsed.substring(start, end)}$suffix';
  }

  /// Strips Markdown punctuation cleanly for plain-text export.
  static String toPlainText(Note note) {
    final lines = note.body.split('\n').map((l) {
      return l
          .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
          .replaceFirst(RegExp(r'^>\s+'), '')
          .replaceAll('**', '')
          .replaceAll('~~', '')
          .replaceAll('`', '');
    });
    return '${note.title}\n${'=' * note.title.length}\n\n${lines.join('\n')}';
  }

  /// Exports note in Markdown with lightweight YAML-style metadata header.
  static String toMarkdownWithFrontmatter(
    Note note, {
    List<String> tagNames = const [],
    String? folderName,
    String? collectionName,
  }) {
    final buf = StringBuffer()
      ..writeln('---')
      ..writeln('id: ${note.id}')
      ..writeln('title: ${note.title}')
      ..writeln('format: ${note.contentFormat.name}');
    if (note.isJournalEntry && note.journalDate != null) {
      buf.writeln('journal_date: ${note.journalDate!.toIsoDate()}');
    }
    if (note.moodTag != null && note.moodTag!.isNotEmpty) {
      buf.writeln('mood: ${note.moodTag}');
    }
    if (folderName != null && folderName.isNotEmpty) {
      buf.writeln('folder: $folderName');
    }
    if (collectionName != null && collectionName.isNotEmpty) {
      buf.writeln('collection: $collectionName');
    }
    if (tagNames.isNotEmpty) {
      buf.writeln('tags: ${tagNames.join(', ')}');
    }
    buf.writeln(
      'created_at_utc: ${note.lifecycle.createdAtUtc.toIso8601String()}',
    );
    buf.writeln(
      'updated_at_utc: ${note.lifecycle.updatedAtUtc.toIso8601String()}',
    );
    buf.writeln('---');
    buf.writeln();
    buf.writeln(note.body);
    return buf.toString();
  }

  /// Exports a sanitized static HTML document without any executable script blocks.
  static String toSanitizedHtml(List<Note> notes) {
    final buf = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln(
        '<html lang="en"><head><meta charset="utf-8"><title>Notes Export</title></head><body>',
      );
    for (final n in notes) {
      buf.writeln('<article data-id="${_escHtml(n.id)}">');
      buf.writeln('<h1>${_escHtml(n.title)}</h1>');
      if (n.isJournalEntry && n.journalDate != null) {
        buf.writeln(
          '<p><em>Journal Date: ${_escHtml(n.journalDate!.toIsoDate())}</em></p>',
        );
      }
      final safeBody = sanitizeRichContentToSafeMarkdown(n.body);
      for (final line in safeBody.split('\n')) {
        if (line.trim().isEmpty) continue;
        buf.writeln('<p>${_escHtml(line)}</p>');
      }
      buf.writeln('</article>');
    }
    buf.writeln('</body></html>');
    return buf.toString();
  }

  static String toStructuredJson({
    required List<Note> notes,
    Map<String, List<String>> tagsByNoteId = const {},
    Map<String, String> folderNamesById = const {},
    Map<String, String> collectionNamesById = const {},
    Map<String, List<NoteRevision>> revisionsByNoteId = const {},
    Map<String, List<AttachmentMetadata>> attachmentsByNoteId = const {},
  }) {
    final payload = {
      'schema': 'alt-notes-export/v1',
      'exported_at_utc': DateTime.now().toUtc().toIso8601String(),
      'notes': [
        for (final n in notes)
          {
            'id': n.id,
            'title': n.title,
            'body': n.body,
            'format': n.contentFormat.name,
            'is_pinned': n.isPinned,
            'is_draft': n.isDraft,
            'is_template': n.isTemplate,
            'is_journal_entry': n.isJournalEntry,
            'journal_date': n.journalDate?.toIsoDate(),
            'mood_tag': n.moodTag,
            'folder_name': folderNamesById[n.folderId] ?? n.folderName,
            'collection_name': collectionNamesById[n.collectionId],
            'tags': tagsByNoteId[n.id] ?? const <String>[],
            'created_at_utc': n.lifecycle.createdAtUtc.toIso8601String(),
            'updated_at_utc': n.lifecycle.updatedAtUtc.toIso8601String(),
            'attachments': [
              for (final a
                  in attachmentsByNoteId[n.id] ?? const <AttachmentMetadata>[])
                {
                  'id': a.id,
                  'file_name': a.fileName,
                  'mime_type': a.mimeType,
                  'size_bytes': a.sizeBytes,
                  'sha256_hex': a.sha256Hex,
                  'relative_storage_path': a.relativeStoragePath,
                },
            ],
            'revisions': [
              for (final r in revisionsByNoteId[n.id] ?? const <NoteRevision>[])
                {
                  'note_version': r.noteVersion,
                  'title_snapshot': r.titleSnapshot,
                  'body_snapshot': r.bodySnapshot,
                  'change_summary': r.changeSummary,
                  'created_at_utc': r.createdAtUtc.toIso8601String(),
                },
            ],
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Parses & security-validates JSON, Markdown, or plain-text imports with preview.
  static NoteImportPreview parseImportPreview({
    required String rawPayload,
    required IdGenerator ids,
    required Set<String> existingLowerTitles,
    required DateTime nowUtc,
  }) {
    if (rawPayload.length > maxImportBytes) {
      throw const SecurityValidationException(
        'Notes import payload exceeds 4 MB safety bound.',
      );
    }
    if (rawPayload.contains('\u0000')) {
      throw const SecurityValidationException(
        'Notes import payload contains forbidden control characters.',
      );
    }

    final trimmed = rawPayload.trim();
    if (trimmed.isEmpty) {
      return const NoteImportPreview(
        candidates: [],
        warnings: [],
        errors: ['Import payload is empty.'],
      );
    }

    final utc = nowUtc.toUtc();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      return _parseJsonImport(
        trimmed,
        ids: ids,
        existingLowerTitles: existingLowerTitles,
        utc: utc,
      );
    }

    final sanitized = sanitizeRichContentToSafeMarkdown(rawPayload);
    final lines = sanitized.split('\n');
    var title = 'Imported Note';
    var bodyStart = 0;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      if (line.startsWith('# ')) {
        title = line.substring(2).trim();
        bodyStart = i + 1;
      } else {
        title = line.length > 80 ? line.substring(0, 80) : line;
      }
      break;
    }
    if (title.isEmpty) title = 'Imported Note';
    final body = bodyStart > 0 && bodyStart < lines.length
        ? lines.sublist(bodyStart).join('\n').trim()
        : sanitized.trim();
    final isDup = existingLowerTitles.contains(title.toLowerCase());
    return NoteImportPreview(
      candidates: [
        NoteImportCandidate(
          note: Note(
            id: ids.nextId(),
            title: title,
            body: body,
            lifecycle: LifecycleMetadata.created(utc),
          ),
          tagNames: const [],
          isDuplicateTitle: isDup,
        ),
      ],
      warnings: isDup
          ? ['Duplicate title "$title" detected against existing notes.']
          : const [],
      errors: const [],
    );
  }

  static NoteImportPreview _parseJsonImport(
    String rawJson, {
    required IdGenerator ids,
    required Set<String> existingLowerTitles,
    required DateTime utc,
  }) {
    final candidates = <NoteImportCandidate>[];
    final warnings = <String>[];
    final errors = <String>[];

    dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (e) {
      return NoteImportPreview(
        candidates: const [],
        warnings: const [],
        errors: ['Invalid JSON syntax: $e'],
      );
    }

    final rawList = decoded is Map<String, dynamic>
        ? decoded['notes']
        : (decoded is List ? decoded : null);
    if (rawList is! List) {
      return const NoteImportPreview(
        candidates: [],
        warnings: [],
        errors: ['JSON import must contain a "notes" array or list of notes.'],
      );
    }

    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is! Map) {
        errors.add('Entry #$i is not an object.');
        continue;
      }
      final rawTitle = item['title']?.toString().trim() ?? '';
      if (rawTitle.isEmpty) {
        errors.add('Entry #$i is missing a non-empty title.');
        continue;
      }
      final safeTitle = sanitizeRichContentToSafeMarkdown(rawTitle).trim();
      final rawBody = item['body']?.toString() ?? '';
      final safeBody = sanitizeRichContentToSafeMarkdown(rawBody);
      final isJournal = item['is_journal_entry'] == true;
      LocalDate? jDate;
      if (item['journal_date'] is String) {
        try {
          jDate = LocalDate.parse(item['journal_date'] as String);
        } catch (_) {
          warnings.add('Entry "$safeTitle" had invalid journal_date; cleared.');
        }
      }
      final tags = item['tags'] is List
          ? (item['tags'] as List)
                .map((e) => e.toString().trim())
                .where((s) => s.isNotEmpty)
                .toList()
          : const <String>[];
      final isDup = existingLowerTitles.contains(safeTitle.toLowerCase());
      if (isDup) {
        warnings.add('Duplicate title detected: "$safeTitle".');
      }
      candidates.add(
        NoteImportCandidate(
          note: Note(
            id: ids.nextId(),
            title: safeTitle,
            body: safeBody,
            isPinned: item['is_pinned'] == true,
            isDraft: item['is_draft'] == true,
            isTemplate: item['is_template'] == true,
            isJournalEntry: isJournal,
            journalDate: jDate,
            moodTag: item['mood_tag']?.toString(),
            contentFormat: item['format'] == 'plainText'
                ? NoteContentFormat.plainText
                : NoteContentFormat.markdown,
            lifecycle: LifecycleMetadata.created(utc),
          ),
          tagNames: tags,
          isDuplicateTitle: isDup,
          folderNameHint: item['folder_name']?.toString(),
          collectionNameHint: item['collection_name']?.toString(),
        ),
      );
    }

    return NoteImportPreview(
      candidates: candidates,
      warnings: warnings,
      errors: errors,
    );
  }

  /// Exports a sanitized static PDF 1.4 document for one or more notes.
  static Uint8List toPdfBytes({
    required List<Note> notes,
    Map<String, List<String>> tagsByNoteId = const {},
    Map<String, String> folderNamesById = const {},
  }) {
    final lines = <String>[];
    for (var i = 0; i < notes.length; i++) {
      final n = notes[i];
      if (i > 0) lines.add('----------------------------------------');
      lines.add('# ${n.title}');
      final metaParts = <String>[];
      if (n.isJournalEntry && n.journalDate != null) {
        metaParts.add('Journal ${n.journalDate!.toIsoDate()}');
      }
      final folder = folderNamesById[n.folderId] ?? n.folderName;
      if (folder != null && folder.isNotEmpty) {
        metaParts.add('Folder: $folder');
      }
      final tags = tagsByNoteId[n.id] ?? const <String>[];
      if (tags.isNotEmpty) {
        metaParts.add('Tags: ${tags.join(', ')}');
      }
      if (metaParts.isNotEmpty) {
        lines.add(metaParts.join(' | '));
      }
      lines.add('');
      final safeBody = sanitizeRichContentToSafeMarkdown(n.body);
      lines.addAll(safeBody.split('\n'));
      lines.add('');
    }
    return DocumentExportCodec.generatePdfBytes(
      title: 'Activity & Learning Tracker — Notes & Journal Export',
      subtitle: '${notes.length} note(s) exported offline',
      lines: lines,
      generatedAtUtc: DateTime.now().toUtc(),
    );
  }

  static String _escHtml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}

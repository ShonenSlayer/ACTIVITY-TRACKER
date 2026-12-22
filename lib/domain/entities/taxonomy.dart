import 'package:activity_learning_tracker/core/lifecycle/lifecycle_metadata.dart';
import 'package:activity_learning_tracker/core/validation/input_validators.dart';

/// Hierarchical user taxonomy category.
final class Category {
  Category({
    required this.id,
    required String name,
    required this.lifecycle,
    this.parentId,
    this.colorHex,
  }) : name = InputValidators.requireNonEmpty(name, field: 'category.name') {
    InputValidators.requireUuid(id, field: 'category.id');
    if (parentId == id) {
      throw ArgumentError('Category cannot be its own parent.');
    }
  }

  final String id;
  final String name;
  final String? parentId;
  final String? colorHex;
  final LifecycleMetadata lifecycle;
}

/// Reusable label across activities, learning items, tasks, and notes.
final class Tag {
  Tag({required this.id, required String name, required this.createdAtUtc})
    : name = InputValidators.requireNonEmpty(name, field: 'tag.name') {
    InputValidators.requireUuid(id, field: 'tag.id');
  }

  final String id;
  final String name;
  final DateTime createdAtUtc;
}

/// Supported custom field value modalities.
enum CustomFieldType { text, number, boolean }

/// User-defined custom field schema entry.
final class CustomFieldDefinition {
  CustomFieldDefinition({
    required this.id,
    required String name,
    required this.fieldType,
    required this.lifecycle,
  }) : name = InputValidators.requireNonEmpty(name, field: 'customField.name') {
    InputValidators.requireUuid(id, field: 'customField.id');
  }

  final String id;
  final String name;
  final CustomFieldType fieldType;
  final LifecycleMetadata lifecycle;
}

/// Typed value assigned to an [ActivityDefinition] for a [CustomFieldDefinition].
final class ActivityCustomFieldValue {
  ActivityCustomFieldValue({
    required this.id,
    required this.activityId,
    required this.fieldId,
    required this.valueText,
    required this.updatedAtUtc,
  }) {
    InputValidators.requireUuid(id, field: 'customFieldValue.id');
    InputValidators.requireUuid(
      activityId,
      field: 'customFieldValue.activityId',
    );
    InputValidators.requireUuid(fieldId, field: 'customFieldValue.fieldId');
  }

  final String id;
  final String activityId;
  final String fieldId;
  final String valueText;
  final DateTime updatedAtUtc;
}

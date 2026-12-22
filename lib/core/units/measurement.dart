import 'package:activity_learning_tracker/core/errors/domain_errors.dart';

/// Supported tracking measurement modalities.
enum MeasurementKind {
  boolean,
  count,
  duration,
  distance,
  quantity,
  percentage,
  milestone,
  customNumeric,
}

enum TargetDirection { atLeast, atMost, exact, none }

/// Defines unit, precision, bounds, and display rules for a measurement.
final class MeasurementDefinition {
  const MeasurementDefinition({
    required this.kind,
    required this.unit,
    this.precision = 0,
    this.minValue = 0,
    this.maxValue,
    this.targetValue,
    this.targetDirection = TargetDirection.atLeast,
    this.displayFormat = '{value} {unit}',
  });

  final MeasurementKind kind;
  final String unit;
  final int precision;
  final double minValue;
  final double? maxValue;
  final double? targetValue;
  final TargetDirection targetDirection;
  final String displayFormat;

  void validate() {
    if (unit.trim().isEmpty) {
      throw const ValidationException('Measurement unit must not be empty.');
    }
    if (precision < 0 || precision > 6) {
      throw const ValidationException(
        'Measurement precision must be between 0 and 6.',
      );
    }
    if (maxValue != null && maxValue! < minValue) {
      throw const ValidationException('maxValue cannot be less than minValue.');
    }
    if (kind == MeasurementKind.percentage &&
        (minValue < 0 || (maxValue != null && maxValue! > 100))) {
      throw const ValidationException(
        'Percentage measurements must stay within 0..100.',
      );
    }
  }

  void validateValue(double value) {
    if (value.isNaN || value.isInfinite) {
      throw const ValidationException('Measurement value must be finite.');
    }
    if (value < minValue) {
      throw ValidationException(
        'Value $value is below minValue $minValue for unit $unit.',
      );
    }
    if (maxValue != null && value > maxValue!) {
      throw ValidationException(
        'Value $value exceeds maxValue $maxValue for unit $unit.',
      );
    }
  }
}

/// Recorded numeric measurement stamped with its unit to prevent invalid sums.
final class MeasurementValue {
  const MeasurementValue({
    required this.kind,
    required this.unit,
    required this.numericValue,
  });

  final MeasurementKind kind;
  final String unit;
  final double numericValue;

  /// Sums measurements only when both kind and canonical unit match.
  static MeasurementValue sumSameUnit(Iterable<MeasurementValue> values) {
    final iterator = values.iterator;
    if (!iterator.moveNext()) {
      throw const ValidationException('Cannot sum an empty measurement list.');
    }
    final first = iterator.current;
    var total = first.numericValue;
    while (iterator.moveNext()) {
      final next = iterator.current;
      if (next.kind != first.kind || next.unit != first.unit) {
        throw IncompatibleUnitException(
          'Cannot aggregate ${next.kind.name} (${next.unit}) '
          'with ${first.kind.name} (${first.unit}).',
        );
      }
      total += next.numericValue;
    }
    return MeasurementValue(
      kind: first.kind,
      unit: first.unit,
      numericValue: total,
    );
  }
}

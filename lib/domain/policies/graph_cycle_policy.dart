import 'package:activity_learning_tracker/core/errors/domain_errors.dart';

/// Validates that adding a directed edge `(fromId -> toId)` into [adjacency]
/// does not introduce a self-loop or cycle.
abstract final class GraphCyclePolicy {
  static void assertAcyclicEdge({
    required String fromId,
    required String toId,
    required Map<String, Iterable<String>> adjacency,
    String relationLabel = 'relationship',
  }) {
    if (fromId == toId) {
      throw CycleDetectedException(
        'Self-referential $relationLabel is not allowed for "$fromId".',
      );
    }

    // Adding edge fromId -> toId creates a cycle iff fromId is reachable from toId.
    final visited = <String>{};
    final stack = <String>[toId];
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current == fromId) {
        throw CycleDetectedException(
          'Adding $relationLabel "$fromId -> $toId" creates a cycle.',
        );
      }
      if (!visited.add(current)) continue;
      final neighbors = adjacency[current];
      if (neighbors != null) {
        for (final next in neighbors) {
          if (!visited.contains(next)) {
            stack.add(next);
          }
        }
      }
    }
  }
}

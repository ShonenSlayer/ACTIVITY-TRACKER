import 'package:activity_learning_tracker/app/design_system/design_tokens.dart';
import 'package:material_ui/material_ui.dart';

enum AppSemanticTone { neutral, info, success, warning, error }

/// Calm, bordered card container built on centralized design tokens.
class AppCard extends StatelessWidget {
  const AppCard({
    required this.child,
    this.padding,
    this.density = AppDensityMode.comfortable,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final AppDensityMode density;

  @override
  Widget build(BuildContext context) {
    final p = AppSpacing.scaled(AppSpacing.md, density);
    return Card(
      child: Padding(padding: padding ?? EdgeInsets.all(p), child: child),
    );
  }
}

/// Semantic badge pairing an explicit icon and label so color is never sole signal.
class AppStatusBadge extends StatelessWidget {
  const AppStatusBadge({
    required this.label,
    required this.tone,
    this.icon,
    super.key,
  });

  final String label;
  final AppSemanticTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final semantic = Theme.of(context).semanticColors;
    final (bg, fg, defaultIcon) = switch (tone) {
      AppSemanticTone.success => (
        semantic.successContainer,
        semantic.onSuccessContainer,
        Icons.check_circle_outline,
      ),
      AppSemanticTone.warning => (
        semantic.warningContainer,
        semantic.onWarningContainer,
        Icons.warning_amber_rounded,
      ),
      AppSemanticTone.error => (
        semantic.errorContainer,
        semantic.onErrorContainer,
        Icons.error_outline,
      ),
      AppSemanticTone.info => (
        semantic.infoContainer,
        semantic.onInfoContainer,
        Icons.info_outline,
      ),
      AppSemanticTone.neutral => (
        semantic.surfaceSubtle,
        Theme.of(context).colorScheme.onSurface,
        Icons.circle_outlined,
      ),
    };

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: semantic.borderSubtle),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon ?? defaultIcon, size: AppIconSizes.sm, color: fg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                softWrap: true,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Consistent section heading with optional trailing action.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    required this.title,
    this.subtitle,
    this.trailing,
    this.headingLevel = 1,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final int headingLevel;

  @override
  Widget build(BuildContext context) {
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          headingLevel: headingLevel,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (trailing != null && constraints.maxWidth < 600) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: AppSpacing.sm),
              trailing!,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleBlock),
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * 0.55,
                ),
                child: trailing!,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Standard accessible primary action button respecting minimum touch target.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.semanticLabel,
    this.focusNode,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? semanticLabel;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final textChild = semanticLabel == null
        ? Text(label)
        : Semantics(
            label: semanticLabel,
            excludeSemantics: true,
            child: Text(label),
          );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: icon == null
          ? FilledButton(
              focusNode: focusNode,
              onPressed: onPressed,
              child: textChild,
            )
          : FilledButton.icon(
              focusNode: focusNode,
              onPressed: onPressed,
              icon: Icon(icon, size: AppIconSizes.md),
              label: textChild,
            ),
    );
  }
}

/// Standard accessible secondary action button.
class AppSecondaryButton extends StatelessWidget {
  const AppSecondaryButton({
    required this.label,
    required this.onPressed,
    this.icon,
    this.semanticLabel,
    this.focusNode,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final String? semanticLabel;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final textChild = semanticLabel == null
        ? Text(label)
        : Semantics(
            label: semanticLabel,
            excludeSemantics: true,
            child: Text(label),
          );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: icon == null
          ? OutlinedButton(
              focusNode: focusNode,
              onPressed: onPressed,
              child: textChild,
            )
          : OutlinedButton.icon(
              focusNode: focusNode,
              onPressed: onPressed,
              icon: Icon(icon, size: AppIconSizes.md),
              label: textChild,
            ),
    );
  }
}

/// Accessible text input wrapper with explicit label, keyboard hint, and error text support.
class AppTextInput extends StatelessWidget {
  const AppTextInput({
    required this.label,
    this.controller,
    this.hintText,
    this.errorText,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.maxLines = 1,
    this.obscureText = false,
    this.enabled = true,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final String? hintText;
  final String? errorText;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final int maxLines;
  final bool obscureText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      maxLines: obscureText ? 1 : maxLines,
      obscureText: obscureText,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        errorText: errorText,
      ),
    );
  }
}

/// Accessible confirmation dialog returning `true` when confirmed.
Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Accessible chart-placeholder pattern pairing visual bars with a data-table mode.
class AppAccessibleChartPlaceholder extends StatefulWidget {
  const AppAccessibleChartPlaceholder({
    required this.title,
    required this.rows,
    this.isSampleData = true,
    super.key,
  });

  final String title;
  final List<({String label, double value, String unit})> rows;
  final bool isSampleData;

  @override
  State<AppAccessibleChartPlaceholder> createState() =>
      _AppAccessibleChartPlaceholderState();
}

class _AppAccessibleChartPlaceholderState
    extends State<AppAccessibleChartPlaceholder> {
  bool _showTable = false;

  @override
  Widget build(BuildContext context) {
    final maxValue = widget.rows.fold<double>(
      1,
      (prev, r) => r.value > prev ? r.value : prev,
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Semantics(
                header: true,
                headingLevel: 2,
                child: Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (widget.isSampleData)
                    const AppStatusBadge(
                      label: 'Sample Preview',
                      tone: AppSemanticTone.info,
                    ),
                  AppSecondaryButton(
                    label: _showTable ? 'Bar View' : 'Table View',
                    icon: _showTable
                        ? Icons.bar_chart
                        : Icons.table_chart_outlined,
                    onPressed: () => setState(() => _showTable = !_showTable),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (widget.rows.isEmpty)
            const Text('No recorded data available for chart.')
          else if (_showTable)
            Semantics(
              container: true,
              label:
                  '${widget.title} data table with ${widget.rows.length} rows',
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 48,
                  dataRowMaxHeight: double.infinity,
                  columns: const [
                    DataColumn(label: Text('Label')),
                    DataColumn(label: Text('Value'), numeric: true),
                  ],
                  rows: [
                    for (final row in widget.rows)
                      DataRow(
                        cells: [
                          DataCell(Text(row.label)),
                          DataCell(Text('${row.value} ${row.unit}')),
                        ],
                      ),
                  ],
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 460;
                return Column(
                  children: [
                    for (final row in widget.rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Semantics(
                          container: true,
                          excludeSemantics: true,
                          label: '${row.label}: ${row.value} ${row.unit}',
                          child: narrow
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            row.label,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium,
                                          ),
                                        ),
                                        Text('${row.value} ${row.unit}'),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    LinearProgressIndicator(
                                      value: (row.value / maxValue).clamp(
                                        0.0,
                                        1.0,
                                      ),
                                      minHeight: 10,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  ],
                                )
                              : Row(
                                  children: [
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minWidth: 72,
                                        maxWidth: 140,
                                      ),
                                      child: Text(
                                        row.label,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: LinearProgressIndicator(
                                        value: (row.value / maxValue).clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        minHeight: 10,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      flex: 0,
                                      child: Text('${row.value} ${row.unit}'),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

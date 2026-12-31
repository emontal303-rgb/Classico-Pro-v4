import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Column definition for [DesktopDataGrid].
class DesktopGridColumn {
  const DesktopGridColumn({
    required this.label,
    this.flex = 1,
    this.fixedWidth,
    this.alignment = AlignmentDirectional.centerStart,
  });

  final String label;
  final int flex;
  final double? fixedWidth;
  final AlignmentDirectional alignment;
}

/// Row item rendered inside [DesktopDataGrid] (either a full-width centered
/// section header or a normal data row with optional selection/hover/checkbox).
class DesktopGridRow {
  const DesktopGridRow({
    this.key,
    required this.cells,
    this.backgroundColor,
    this.leadingAccentColor,
    this.height = 48,
    this.selected = false,
    this.onTap,
    this.onToggleSelect,
    this.groupBanner,
  });

  const DesktopGridRow.groupBanner({
    this.key,
    required Widget banner,
    this.backgroundColor,
    this.height = 40,
  }) : cells = const <Widget>[],
       leadingAccentColor = null,
       selected = false,
       onTap = null,
       onToggleSelect = null,
       groupBanner = banner;

  final Key? key;
  final List<Widget> cells;
  final Color? backgroundColor;
  final Color? leadingAccentColor;
  final double height;
  final bool selected;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onToggleSelect;
  final Widget? groupBanner;
}

/// High-density virtualized Desktop data grid with sticky header, full-width
/// grouped section headers, leading selection accent bar, and zero dependency
/// on `material_ui` (avoiding `data_table_2 3.0.0` `DataCell` type mismatch).
class DesktopDataGrid extends StatelessWidget {
  const DesktopDataGrid({
    super.key,
    required this.columns,
    required this.rows,
    this.minWidth = 620,
    this.showCheckboxes = false,
    this.allSelected = false,
    this.onToggleSelectAll,
    this.emptyChild,
  });

  final List<DesktopGridColumn> columns;
  final List<DesktopGridRow> rows;
  final double minWidth;
  final bool showCheckboxes;
  final bool allSelected;
  final ValueChanged<bool>? onToggleSelectAll;
  final Widget? emptyChild;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    if (rows.isEmpty) {
      return emptyChild ?? const Center(child: Text('لا توجد بيانات.'));
    }

    return LayoutBuilder(
      builder: (BuildContext _, BoxConstraints constraints) {
        final double width = constraints.maxWidth > minWidth
            ? constraints.maxWidth
            : minWidth;
        final Widget content = SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Sticky heading row
              Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: tokens.surfaceHeader,
                  border: Border(
                    bottom: BorderSide(color: tokens.borderSubtle),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    if (showCheckboxes)
                      SizedBox(
                        width: 38,
                        child: Checkbox(
                          value: allSelected,
                          onChanged: (bool? v) =>
                              onToggleSelectAll?.call(v ?? false),
                        ),
                      ),
                    for (final DesktopGridColumn col in columns)
                      _buildColumnBox(
                        col,
                        Text(
                          col.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: tokens.textSecondary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (BuildContext _, int index) {
                    final DesktopGridRow row = rows[index];
                    if (row.groupBanner != null) {
                      return Container(
                        key: row.key,
                        constraints: BoxConstraints(minHeight: row.height),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: row.backgroundColor ?? tokens.surfaceHeader,
                          border: Border(
                            bottom: BorderSide(color: tokens.borderSubtle),
                          ),
                        ),
                        child: row.groupBanner,
                      );
                    }
                    final Widget rowBody = Container(
                      constraints: BoxConstraints(minHeight: row.height),
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: row.backgroundColor ?? tokens.surface,
                        border: BorderDirectional(
                          bottom: BorderSide(
                            color: tokens.borderSubtle,
                            width: 0.7,
                          ),
                          start: row.leadingAccentColor != null
                              ? BorderSide(
                                  color: row.leadingAccentColor!,
                                  width: 3,
                                )
                              : BorderSide.none,
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          if (showCheckboxes)
                            SizedBox(
                              width: 38,
                              child: Checkbox(
                                value: row.selected,
                                onChanged: (bool? v) =>
                                    row.onToggleSelect?.call(v ?? false),
                              ),
                            ),
                          for (int i = 0; i < columns.length; i++)
                            _buildColumnBox(
                              columns[i],
                              i < row.cells.length
                                  ? row.cells[i]
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    );
                    if (row.onTap == null) {
                      return KeyedSubtree(key: row.key, child: rowBody);
                    }
                    return Material(
                      key: row.key,
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: row.onTap,
                        hoverColor: tokens.surfaceHover,
                        child: rowBody,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );

        if (constraints.maxWidth >= minWidth) {
          return content;
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: content,
        );
      },
    );
  }

  Widget _buildColumnBox(DesktopGridColumn col, Widget child) {
    final Widget aligned = Align(
      alignment: col.alignment,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: child,
      ),
    );
    if (col.fixedWidth != null) {
      return SizedBox(width: col.fixedWidth, child: aligned);
    }
    return Expanded(flex: col.flex, child: aligned);
  }
}

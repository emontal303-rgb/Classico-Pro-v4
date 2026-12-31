import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared Desktop side-panel width so resizing on one page stays consistent
/// across all split-view Desktop pages during the session.
class DesktopSidePanelWidthController extends Notifier<double> {
  static const double defaultWidth = 400;
  static const double minWidth = 320;
  static const double maxWidth = 560;

  @override
  double build() => defaultWidth;

  void setWidth(double value, {double? maxAllowed}) {
    final double upper = (maxAllowed != null && maxAllowed > minWidth)
        ? (maxAllowed < maxWidth ? maxAllowed : maxWidth)
        : maxWidth;
    state = value.clamp(minWidth, upper);
  }

  void reset() => state = defaultWidth;
}

final NotifierProvider<DesktopSidePanelWidthController, double>
desktopSidePanelWidthProvider =
    NotifierProvider<DesktopSidePanelWidthController, double>(
      DesktopSidePanelWidthController.new,
    );

/// Excel-style draggable split view for Desktop RTL/LTR pages with a resizable
/// end side panel. Double-click the handle to reset width to `320px`.
class DesktopResizableSplit extends ConsumerStatefulWidget {
  const DesktopResizableSplit({
    super.key,
    required this.main,
    required this.sidePanel,
    this.handleWidth = 10,
  });

  final Widget main;
  final Widget sidePanel;
  final double handleWidth;

  @override
  ConsumerState<DesktopResizableSplit> createState() =>
      _DesktopResizableSplitState();
}

class _DesktopResizableSplitState extends ConsumerState<DesktopResizableSplit> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final double rawWidth = ref.watch(desktopSidePanelWidthProvider);
    final bool isRtl = Directionality.of(context) == TextDirection.rtl;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double maxAllowed = constraints.maxWidth.isFinite
            ? constraints.maxWidth * 0.60
            : DesktopSidePanelWidthController.maxWidth;
        final double upper = maxAllowed > DesktopSidePanelWidthController.minWidth
            ? (maxAllowed < DesktopSidePanelWidthController.maxWidth
                ? maxAllowed
                : DesktopSidePanelWidthController.maxWidth)
            : DesktopSidePanelWidthController.minWidth;
        final double effectiveWidth = rawWidth.clamp(
          DesktopSidePanelWidthController.minWidth,
          upper,
        );
        final bool active = _hovered || _dragging;

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: widget.main),
            MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => setState(() => _dragging = true),
                onHorizontalDragEnd: (_) => setState(() => _dragging = false),
                onHorizontalDragCancel: () => setState(() => _dragging = false),
                onHorizontalDragUpdate: (DragUpdateDetails details) {
                  // RTL: [sidePanel] | [handle] | [main], so dragging right (+dx) widens sidePanel.
                  // LTR: [main] | [handle] | [sidePanel], so dragging left (-dx) widens sidePanel.
                  final double delta = isRtl ? details.delta.dx : -details.delta.dx;
                  ref.read(desktopSidePanelWidthProvider.notifier).setWidth(
                    effectiveWidth + delta,
                    maxAllowed: maxAllowed,
                  );
                },
                onDoubleTap: () =>
                    ref.read(desktopSidePanelWidthProvider.notifier).reset(),
                child: Tooltip(
                  message: 'اسحب لتغيير العرض (نقرتين لإعادة الضبط)',
                  child: SizedBox(
                    width: widget.handleWidth,
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: active ? 4 : 2,
                        height: active ? 72 : 36,
                        decoration: BoxDecoration(
                          color: active ? tokens.accent : tokens.borderStrong,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: effectiveWidth,
              child: widget.sidePanel,
            ),
          ],
        );
      },
    );
  }
}

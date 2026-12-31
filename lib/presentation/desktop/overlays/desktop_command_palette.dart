import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/autocomplete_controller.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/overlays/desktop_command_palette_tile.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop `Ctrl+K` Command Palette with full keyboard arrow navigation,
/// modal scrim dismissal, and truthful connectivity refresh feedback.
class DesktopCommandPalette extends ConsumerStatefulWidget {
  const DesktopCommandPalette({super.key, required this.onNavigate});

  final ValueChanged<String> onNavigate;

  @override
  ConsumerState<DesktopCommandPalette> createState() =>
      _DesktopCommandPaletteState();
}

class _DesktopCommandPaletteState extends ConsumerState<DesktopCommandPalette> {
  final TextEditingController _queryController = TextEditingController();
  String _query = '';
  int _selectedIndex = 0;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _close() {
    _queryController.clear();
    setState(() {
      _query = '';
      _selectedIndex = 0;
    });
    ref.read(commandPaletteOpenProvider.notifier).close();
  }

  Future<void> _refreshConnectivity() async {
    _close();
    await ref.read(connectivityProvider.notifier).refresh();
    if (!mounted) {
      return;
    }
    final ConnectionSnapshot snap = ref.read(connectivityProvider);
    final ToastController toasts = ref.read(toastProvider.notifier);
    if (snap.kind == ConnectionStatusKind.offline) {
      toasts.warning('الشبكة غير متصلة حالياً (${snap.transportLabel}).');
    } else if (snap.kind == ConnectionStatusKind.weak) {
      toasts.warning('الاتصال ضعيف حالياً (${snap.transportLabel}).');
    } else {
      toasts.success('الشبكة متصلة (${snap.transportLabel}).');
    }
  }

  List<DesktopPaletteAction> _buildActions() {
    final List<DesktopPaletteAction> actions = <DesktopPaletteAction>[
      for (final AppDestination d in AppRoutes.destinations)
        DesktopPaletteAction(
          title: 'الانتقال إلى ${d.label}',
          subtitle: d.description,
          icon: d.activeIcon,
          trailingLabel: d.shortcutLabel,
          onSelect: () {
            widget.onNavigate(d.path);
            _close();
          },
        ),
      DesktopPaletteAction(
        title: 'اليومية وتقفيل الوردية (Z-Report)',
        subtitle: 'فتح شاشة اليومية وجرد الدرج ومراجعة حركات الوردية',
        icon: AppIcons.notebook,
        trailingLabel: 'F9',
        onSelect: () {
          ref.read(requestedSettingsTabProvider.notifier).request('journal');
          widget.onNavigate(AppRoutes.settings);
          _close();
        },
      ),
      DesktopPaletteAction(
        title: 'تبديل الوضع الليلي / النهاري',
        subtitle: 'تغيير المظهر بين Gaming Lounge Dark و Daylight Light',
        icon: AppIcons.sun,
        trailingLabel: 'ثيم',
        onSelect: () {
          ref.read(themeModeProvider.notifier).toggle();
          _close();
        },
      ),
      DesktopPaletteAction(
        title: 'تكبير حجم الخط',
        subtitle: 'رفع مقياس العرض ضمن النطاق الآمن \u206680%–120%\u2069',
        icon: AppIcons.textScale,
        trailingLabel: '+',
        onSelect: () {
          ref.read(textScaleProvider.notifier).stepUp();
          _close();
        },
      ),
      DesktopPaletteAction(
        title: 'تصغير حجم الخط',
        subtitle: 'خفض مقياس العرض ضمن النطاق الآمن \u206680%–120%\u2069',
        icon: AppIcons.textScale,
        trailingLabel: '-',
        onSelect: () {
          ref.read(textScaleProvider.notifier).stepDown();
          _close();
        },
      ),
      DesktopPaletteAction(
        title: 'فحص حالة الاتصال الآن',
        subtitle: 'إعادة قراءة حالة الشبكة عبر \u2066connectivity_plus\u2069',
        icon: AppIcons.wifiHigh,
        trailingLabel: 'شبكة',
        onSelect: () => unawaited(_refreshConnectivity()),
      ),
    ];

    final String needle =
        AutocompleteSuggestionController.normalizeArabic(_query);
    if (needle.isEmpty) {
      return actions;
    }
    return actions
        .where((DesktopPaletteAction a) {
          final String hay = AutocompleteSuggestionController.normalizeArabic(
            '${a.title} ${a.subtitle} ${a.trailingLabel}',
          );
          return hay.contains(needle);
        })
        .toList(growable: false);
  }

  void _moveSelection(int delta, int count) {
    if (count <= 0) {
      return;
    }
    setState(() {
      _selectedIndex = (_selectedIndex + delta + count) % count;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(commandPaletteOpenProvider)) {
      return const SizedBox.shrink();
    }

    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final List<DesktopPaletteAction> matches = _buildActions();
    final int safeIndex = matches.isEmpty
        ? 0
        : _selectedIndex.clamp(0, matches.length - 1);

    return Positioned.fill(
      child: FocusScope(
        autofocus: true,
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _moveSelection(1, matches.length),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _moveSelection(-1, matches.length),
          },
          child: Stack(
            children: <Widget>[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _close,
                  child: ColoredBox(
                    color: tokens.scrim,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Align(
                alignment: const AlignmentDirectional(0, -0.45),
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: ds.paletteMaxWidth),
                    child: Material(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(ds.cardRadius + 2),
                      clipBehavior: Clip.antiAlias,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(ds.cardRadius + 2),
                          border: Border.all(color: tokens.borderStrong),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: tokens.shadowSoft,
                              blurRadius: 28,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                14,
                                12,
                                10,
                                12,
                              ),
                              child: Row(
                                children: <Widget>[
                                  AppIcons.build(
                                    AppIcons.command,
                                    size: 18,
                                    color: tokens.accent,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextField(
                                      controller: _queryController,
                                      autofocus: true,
                                      onChanged: (String v) => setState(() {
                                        _query = v;
                                        _selectedIndex = 0;
                                      }),
                                      onSubmitted: (_) {
                                        if (matches.isNotEmpty) {
                                          matches[safeIndex].onSelect();
                                        }
                                      },
                                      decoration: const InputDecoration(
                                        hintText: 'ابحث عن قسم أو أمر سريع...',
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        filled: false,
                                        isDense: true,
                                        contentPadding:
                                            EdgeInsetsDirectional.zero,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: _close,
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'إغلاق (\u2066Esc\u2069)',
                                    icon: AppIcons.build(
                                      AppIcons.close,
                                      size: 16,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Divider(color: tokens.borderSubtle),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 340),
                              child: matches.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsetsDirectional.all(
                                        24,
                                      ),
                                      child: Text(
                                        'لا توجد أوامر مطابقة للبحث.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    )
                                  : ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: matches.length,
                                      itemBuilder: (BuildContext _, int i) =>
                                          DesktopCommandPaletteTile(
                                            action: matches[i],
                                            isSelected: i == safeIndex,
                                          ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
                    .animate()
                    .fadeIn(duration: const Duration(milliseconds: 140))
                    .slideY(begin: -0.05, end: 0, curve: Curves.easeOutCubic),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/biometric_auth_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/mobile/auth/mobile_biometric_card.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android Auth Gate (First-Run Setup, Login, Quick PIN Switch)
/// respecting `SafeArea` and `viewInsets`.
class MobileAuthGate extends ConsumerStatefulWidget {
  const MobileAuthGate({super.key});

  @override
  ConsumerState<MobileAuthGate> createState() => _MobileAuthGateState();
}

class _MobileAuthGateState extends ConsumerState<MobileAuthGate> {
  final TextEditingController _bizCtrl = TextEditingController(text: 'Classico Pro');
  final TextEditingController _displayCtrl = TextEditingController(text: 'المدير العام');
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _pinCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _usePinTab = false;
  bool _autoBiometricTried = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(authProvider.notifier).hydrate();
      await ref.read(biometricAuthProvider.notifier).hydrate();
      if (!mounted || _autoBiometricTried) return;
      final BiometricAuthState bio = ref.read(biometricAuthProvider);
      final AuthGateState auth = ref.read(authProvider);
      if (!auth.needsSetup && bio.canPromptLogin) {
        _autoBiometricTried = true;
        final bool ok = await ref
            .read(biometricAuthProvider.notifier)
            .authenticate();
        if (ok && bio.savedUserId != null && mounted) {
          await ref.read(authProvider.notifier).loginWithBiometric(bio.savedUserId!);
        }
      }
    });
  }

  @override
  void dispose() {
    _bizCtrl.dispose();
    _displayCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final AuthGateState auth = ref.watch(authProvider);
    final bool isDark = ref.watch(themeModeProvider) == ThemeMode.dark;

    if (!auth.needsSetup &&
        _userCtrl.text.isEmpty &&
        auth.staffOptions.isNotEmpty) {
      _userCtrl.text = auth.staffOptions.first.username;
    }

    return Material(
      color: tokens.canvas,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsetsDirectional.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: ListView(
            padding: EdgeInsetsDirectional.all(ms.screenPadding + 6),
            children: <Widget>[
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  tooltip: isDark ? 'الوضع النهاري' : 'الوضع الليلي',
                  constraints: BoxConstraints(
                    minWidth: ms.minTouchTarget,
                    minHeight: ms.minTouchTarget,
                  ),
                  onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
                  icon: AppIcons.build(
                    isDark ? AppIcons.sun : AppIcons.moon,
                    size: 22,
                    color: tokens.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Image.asset(
                    BrandAssets.appIconPath,
                    width: 84,
                    height: 84,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                    isAntiAlias: true,
                    errorBuilder: (_, _, _) => AppIcons.build(
                      AppIcons.monitoringActive,
                      size: 48,
                      color: tokens.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                auth.needsSetup ? 'إعداد الحساب الأول' : auth.businessName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                auth.needsSetup
                    ? 'أنشئ حساب المدير وكلمة المرور للبدء'
                    : 'تسجيل الدخول أو تبديل الكاشير السريع',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 22),
              if (auth.isHydrating)
                const Padding(
                  padding: EdgeInsetsDirectional.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (auth.needsSetup) ...<Widget>[
                TextField(
                  controller: _bizCtrl,
                  decoration: const InputDecoration(labelText: 'اسم الصالة / الكافيه'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _displayCtrl,
                  decoration: const InputDecoration(labelText: 'اسم المدير'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _userCtrl,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'اسم المستخدم'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _passCtrl,
                  obscureText: _obscurePassword,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: 'كلمة المرور',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: AppIcons.build(
                        _obscurePassword ? AppIcons.eye : AppIcons.eyeSlash,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pinCtrl,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'PIN سريع (اختياري، 4–6 أرقام)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: ms.primaryActionHeight,
                  child: FilledButton(
                    onPressed: auth.isBusy
                        ? null
                        : () => unawaited(
                              ref.read(authProvider.notifier).completeFirstRunSetup(
                                businessName: _bizCtrl.text,
                                adminDisplayName: _displayCtrl.text,
                                username: _userCtrl.text,
                                password: _passCtrl.text,
                                pin: _pinCtrl.text,
                              ),
                            ),
                    child: const Text('إنشاء الحساب والدخول'),
                  ),
                ),
              ] else ...<Widget>[
                if (ref.watch(biometricAuthProvider).canPromptLogin) ...<Widget>[
                  MobileBiometricCard(
                    userName: ref.watch(biometricAuthProvider).savedUserName ?? '',
                    isBusy: ref.watch(biometricAuthProvider).isBusy,
                    errorMessage: ref.watch(biometricAuthProvider).errorMessage,
                    onPressed: () async {
                      final bio = ref.read(biometricAuthProvider);
                      final bool ok = await ref
                          .read(biometricAuthProvider.notifier)
                          .authenticate();
                      if (ok && bio.savedUserId != null && mounted) {
                        await ref
                            .read(authProvider.notifier)
                            .loginWithBiometric(bio.savedUserId!);
                      }
                    },
                  ),
                ],
                SegmentedButton<bool>(
                  segments: const <ButtonSegment<bool>>[
                    ButtonSegment<bool>(value: false, label: Text('كلمة المرور')),
                    ButtonSegment<bool>(value: true, label: Text('PIN سريع')),
                  ],
                  selected: <bool>{_usePinTab},
                  onSelectionChanged: (Set<bool> s) {
                    ref.read(authProvider.notifier).clearError();
                    setState(() => _usePinTab = s.first);
                  },
                ),
                const SizedBox(height: 16),
                if (!_usePinTab) ...<Widget>[
                  DropdownButtonFormField<String>(
                    initialValue: auth.staffOptions.any(
                      (StaffLoginOption o) => o.username == _userCtrl.text,
                    )
                        ? _userCtrl.text
                        : null,
                    decoration: const InputDecoration(labelText: 'الموظف'),
                    items: auth.staffOptions
                        .map(
                          (StaffLoginOption o) => DropdownMenuItem<String>(
                            value: o.username,
                            child: Text(o.label),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (String? v) {
                      if (v != null) setState(() => _userCtrl.text = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscurePassword,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور',
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: AppIcons.build(
                          _obscurePassword ? AppIcons.eye : AppIcons.eyeSlash,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: ms.primaryActionHeight,
                    child: FilledButton(
                      onPressed: auth.isBusy
                          ? null
                          : () => unawaited(
                                ref.read(authProvider.notifier).loginWithPassword(
                                  username: _userCtrl.text,
                                  password: _passCtrl.text,
                                ),
                              ),
                      child: const Text('تسجيل الدخول'),
                    ),
                  ),
                ] else ...<Widget>[
                  TextField(
                    controller: _pinCtrl,
                    obscureText: true,
                    maxLength: 6,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: AppTypography.tabular(
                      Theme.of(context).textTheme.headlineSmall ??
                          const TextStyle(fontSize: 22),
                    ),
                    decoration: const InputDecoration(
                      labelText: 'رمز PIN السريع',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: ms.primaryActionHeight,
                    child: FilledButton(
                      onPressed: auth.isBusy
                          ? null
                          : () => unawaited(
                                ref
                                    .read(authProvider.notifier)
                                    .switchWithPin(_pinCtrl.text),
                              ),
                      child: const Text('دخول برمز PIN'),
                    ),
                  ),
                ],
              ],
              if (auth.errorMessage != null) ...<Widget>[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsetsDirectional.all(12),
                  decoration: BoxDecoration(
                    color: tokens.dangerSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    auth.errorMessage!,
                    style: TextStyle(color: tokens.danger),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full-window Windows Desktop Auth Gate:
/// - First-Run Setup (zero hardcoded default passwords!)
/// - Staff Username/Password login (with password visibility toggle & Enter)
/// - Quick Cashier PIN Switch tab
class DesktopAuthGate extends ConsumerStatefulWidget {
  const DesktopAuthGate({super.key});

  @override
  ConsumerState<DesktopAuthGate> createState() => _DesktopAuthGateState();
}

class _DesktopAuthGateState extends ConsumerState<DesktopAuthGate> {
  final TextEditingController _bizCtrl = TextEditingController(
    text: 'Classico Pro',
  );
  final TextEditingController _displayCtrl = TextEditingController(
    text: 'المدير العام',
  );
  final TextEditingController _userCtrl = TextEditingController();
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _pinCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _usePinTab = false;
  bool _seedDevices = true;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(authProvider.notifier).hydrate());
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

  Future<void> _submitSetup() async {
    await ref.read(authProvider.notifier).completeFirstRunSetup(
      businessName: _bizCtrl.text,
      adminDisplayName: _displayCtrl.text,
      username: _userCtrl.text,
      password: _passCtrl.text,
      pin: _pinCtrl.text,
      seedStarterDevices: _seedDevices,
    );
  }

  Future<void> _submitLogin() async {
    await ref.read(authProvider.notifier).loginWithPassword(
      username: _userCtrl.text,
      password: _passCtrl.text,
    );
  }

  Future<void> _submitPin() async {
    await ref.read(authProvider.notifier).switchWithPin(_pinCtrl.text);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final AuthGateState auth = ref.watch(authProvider);
    final bool isDark = ref.watch(themeModeProvider) == ThemeMode.dark;

    if (!auth.needsSetup &&
        _userCtrl.text.isEmpty &&
        auth.staffOptions.isNotEmpty) {
      _userCtrl.text = auth.staffOptions.first.username;
    }

    return Material(
      color: tokens.canvas,
      child: Stack(
        children: <Widget>[
          PositionedDirectional(
            top: 16,
            end: 16,
            child: IconButton(
              tooltip: isDark ? 'الوضع النهاري' : 'الوضع الليلي',
              onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
              icon: AppIcons.build(
                isDark ? AppIcons.sun : AppIcons.moon,
                size: 20,
                color: tokens.textSecondary,
              ),
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Container(
                  padding: const EdgeInsetsDirectional.all(28),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(ds.cardRadius + 4),
                    border: Border.all(color: tokens.borderSubtle),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: tokens.shadowSoft,
                        blurRadius: 28,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: auth.isHydrating
                      ? const Padding(
                          padding: EdgeInsetsDirectional.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Center(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.asset(
                                  BrandAssets.appIconPath,
                                  width: 56,
                                  height: 56,
                                  errorBuilder: (_, _, _) => AppIcons.build(
                                    AppIcons.monitoringActive,
                                    size: 40,
                                    color: tokens.accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              auth.needsSetup
                                  ? 'إعداد الحساب الرئيسي الأول'
                                  : auth.businessName,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              auth.needsSetup
                                  ? 'أنشئ حساب المدير العام وكلمة المرور للبدء بأمان.'
                                  : 'سجّل الدخول باسم المستخدم أو برمز PIN السريع',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 18),
                            if (auth.needsSetup)
                              _buildSetupForm(tokens, auth)
                            else
                              _buildLoginForm(tokens, auth),
                            if (auth.errorMessage != null) ...<Widget>[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsetsDirectional.all(10),
                                decoration: BoxDecoration(
                                  color: tokens.dangerSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  auth.errorMessage!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: tokens.danger),
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSetupForm(AppTokens tokens, AuthGateState auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          controller: _bizCtrl,
          decoration: const InputDecoration(
            labelText: 'اسم الصالة / الكافيه',
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _displayCtrl,
          decoration: const InputDecoration(
            labelText: 'اسم المدير الظاهر',
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _userCtrl,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'اسم المستخدم (مثال: admin)',
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _passCtrl,
          obscureText: _obscurePassword,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: 'كلمة المرور',
            isDense: true,
            suffixIcon: IconButton(
              tooltip: _obscurePassword ? 'إظهار' : 'إخفاء',
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              icon: AppIcons.build(
                _obscurePassword ? AppIcons.eye : AppIcons.eyeSlash,
                size: 18,
                color: tokens.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _pinCtrl,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          maxLength: 6,
          decoration: const InputDecoration(
            labelText: 'رمز PIN السريع (اختياري، 4–6 أرقام)',
            counterText: '',
            isDense: true,
          ),
          onSubmitted: (_) => unawaited(_submitSetup()),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _seedDevices,
          dense: true,
          contentPadding: EdgeInsetsDirectional.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('إضافة أجهزة مبدئية (PS 1–4، بلياردو، تنس)'),
          onChanged: (bool? v) => setState(() => _seedDevices = v ?? true),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: auth.isBusy ? null : () => unawaited(_submitSetup()),
          icon: auth.isBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : AppIcons.build(AppIcons.check, size: 18, color: tokens.onAccent),
          label: const Text('إنشاء الحساب والدخول'),
        ),
      ],
    );
  }

  Widget _buildLoginForm(AppTokens tokens, AuthGateState auth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SegmentedButton<bool>(
          segments: <ButtonSegment<bool>>[
            ButtonSegment<bool>(
              value: false,
              label: const Text('كلمة المرور'),
              icon: AppIcons.build(AppIcons.lock, size: 16),
            ),
            ButtonSegment<bool>(
              value: true,
              label: const Text('PIN سريع'),
              icon: AppIcons.build(AppIcons.keypad, size: 16),
            ),
          ],
          selected: <bool>{_usePinTab},
          onSelectionChanged: (Set<bool> s) {
            ref.read(authProvider.notifier).clearError();
            setState(() => _usePinTab = s.first);
          },
        ),
        const SizedBox(height: 14),
        if (!_usePinTab) ...<Widget>[
          DropdownButtonFormField<String>(
            initialValue:
                auth.staffOptions.any(
                  (StaffLoginOption o) => o.username == _userCtrl.text,
                )
                ? _userCtrl.text
                : null,
            decoration: const InputDecoration(
              labelText: 'اختر الموظف',
              isDense: true,
            ),
            items: auth.staffOptions
                .map(
                  (StaffLoginOption o) => DropdownMenuItem<String>(
                    value: o.username,
                    child: Text('${o.label} (\u2066${o.username}\u2069)'),
                  ),
                )
                .toList(growable: false),
            onChanged: (String? val) {
              if (val != null) setState(() => _userCtrl.text = val);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _passCtrl,
            obscureText: _obscurePassword,
            textDirection: TextDirection.ltr,
            autofocus: true,
            onSubmitted: (_) => unawaited(_submitLogin()),
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              isDense: true,
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'إظهار' : 'إخفاء',
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: AppIcons.build(
                  _obscurePassword ? AppIcons.eye : AppIcons.eyeSlash,
                  size: 18,
                  color: tokens.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: auth.isBusy ? null : () => unawaited(_submitLogin()),
            child: const Text('تسجيل الدخول'),
          ),
        ] else ...<Widget>[
          TextField(
            controller: _pinCtrl,
            obscureText: true,
            autofocus: true,
            maxLength: 6,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: AppTypography.tabular(
              Theme.of(context).textTheme.headlineSmall ??
                  const TextStyle(fontSize: 22),
            ),
            decoration: const InputDecoration(
              labelText: 'رمز PIN السريع (4–6 أرقام)',
              counterText: '',
              isDense: true,
            ),
            onSubmitted: (_) => unawaited(_submitPin()),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: auth.isBusy ? null : () => unawaited(_submitPin()),
            icon: AppIcons.build(
              AppIcons.swapUser,
              size: 18,
              color: tokens.onAccent,
            ),
            label: const Text('تبديل / دخول'),
          ),
        ],
      ],
    );
  }
}

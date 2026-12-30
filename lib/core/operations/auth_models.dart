/// Public staff identity summary for Login dropdown & quick PIN switch.
/// Never carries `passwordHash` or `pinHash`.
class StaffLoginOption {
  const StaffLoginOption({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.hasPin,
  });

  final String id;
  final String username;
  final String displayName;
  final String role;
  final bool hasPin;

  String get label =>
      displayName.trim().isNotEmpty ? displayName.trim() : username;
}

class AuthGateState {
  const AuthGateState({
    this.isHydrating = true,
    this.needsSetup = false,
    this.businessName = 'Classico Pro',
    this.staffOptions = const <StaffLoginOption>[],
    this.errorMessage,
    this.isBusy = false,
  });

  final bool isHydrating;
  final bool needsSetup;
  final String businessName;
  final List<StaffLoginOption> staffOptions;
  final String? errorMessage;
  final bool isBusy;

  AuthGateState copyWith({
    bool? isHydrating,
    bool? needsSetup,
    String? businessName,
    List<StaffLoginOption>? staffOptions,
    String? errorMessage,
    bool clearError = false,
    bool? isBusy,
  }) {
    return AuthGateState(
      isHydrating: isHydrating ?? this.isHydrating,
      needsSetup: needsSetup ?? this.needsSetup,
      businessName: businessName ?? this.businessName,
      staffOptions: staffOptions ?? this.staffOptions,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isBusy: isBusy ?? this.isBusy,
    );
  }
}

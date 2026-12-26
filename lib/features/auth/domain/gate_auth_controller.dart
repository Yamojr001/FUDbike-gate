import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';

enum GateAuthStage {
  loading,
  unauthenticated,
  locked,
  needsOfficerSetup,
  authenticated,
}

class GateAuthState {
  const GateAuthState({
    this.stage = GateAuthStage.loading,
    this.user,
    this.isSubmitting = false,
    this.otpSentToEmail,
    this.pinReadyEmail,
    this.resendCooldownSeconds = 0,
    this.errorMessage,
  });

  final GateAuthStage stage;
  final FudUser? user;
  final bool isSubmitting;
  final String? otpSentToEmail;
  final String? pinReadyEmail;
  final int resendCooldownSeconds;
  final String? errorMessage;

  GateAuthState copyWith({
    GateAuthStage? stage,
    FudUser? user,
    bool? isSubmitting,
    String? otpSentToEmail,
    String? pinReadyEmail,
    int? resendCooldownSeconds,
    String? errorMessage,
    bool clearUser = false,
    bool clearOtpEmail = false,
    bool clearPinEmail = false,
    bool clearError = false,
  }) {
    return GateAuthState(
      stage: stage ?? this.stage,
      user: clearUser ? null : (user ?? this.user),
      isSubmitting: isSubmitting ?? this.isSubmitting,
      otpSentToEmail: clearOtpEmail ? null : (otpSentToEmail ?? this.otpSentToEmail),
      pinReadyEmail: clearPinEmail ? null : (pinReadyEmail ?? this.pinReadyEmail),
      resendCooldownSeconds: resendCooldownSeconds ?? this.resendCooldownSeconds,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class GateAuthController extends StateNotifier<GateAuthState> {
  GateAuthController({
    required this.apiClient,
    required this.tokenStorage,
  }) : super(const GateAuthState());

  final FudApiClient apiClient;
  final TokenStorage tokenStorage;
  Timer? _resendTimer;

  static const _deviceId = 'fud_gate_security_mobile';

  bool _isAllowedRole(UserRole role) {
    return role == UserRole.gateSecurity ||
        role == UserRole.security ||
        role == UserRole.superAdmin;
  }

  bool _needsSetup(FudUser user) {
    final missingName = user.fullName == null || user.fullName!.trim().isEmpty;
    final missingPhone = user.phone == null || user.phone!.trim().isEmpty;
    return missingName || missingPhone || !user.hasPin;
  }

  void _startResendCooldown([int seconds = 60]) {
    _resendTimer?.cancel();
    state = state.copyWith(resendCooldownSeconds: seconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final next = state.resendCooldownSeconds - 1;
      if (next <= 0) {
        timer.cancel();
        state = state.copyWith(resendCooldownSeconds: 0);
      } else {
        state = state.copyWith(resendCooldownSeconds: next);
      }
    });
  }

  Future<void> bootstrap() async {
    state = state.copyWith(stage: GateAuthStage.loading, clearError: true);
    final user = await apiClient.restorePersistentSession();
    if (user == null || !_isAllowedRole(user.role)) {
      state = const GateAuthState(stage: GateAuthStage.unauthenticated);
      return;
    }

    final appLock = await apiClient.tokenStorage.isAppLockEnabled();
    final bioEnabled = await apiClient.tokenStorage.isBiometricEnabled();
    final needsQuickUnlock = (appLock || bioEnabled) && (bioEnabled || user.hasPin);
    if (needsQuickUnlock && !_needsSetup(user)) {
      state = GateAuthState(stage: GateAuthStage.locked, user: user);
      return;
    }

    state = GateAuthState(
      stage: _needsSetup(user) ? GateAuthStage.needsOfficerSetup : GateAuthStage.authenticated,
      user: user,
    );
  }

  void completeQuickUnlock() {
    final user = state.user;
    if (user == null) return;
    state = GateAuthState(
      stage: _needsSetup(user) ? GateAuthStage.needsOfficerSetup : GateAuthStage.authenticated,
      user: user,
    );
  }

  String _extractError(Object e, String fallback) {
    if (e is DioException) {
      final msg = e.response?.data is Map ? (e.response!.data as Map)['message'] : null;
      if (msg is String && msg.isNotEmpty) return msg;
      if (msg is List && msg.isNotEmpty) return msg.first.toString();
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout) {
        return 'Cannot reach FUD Bike API server. Make sure backend is running.';
      }
    }
    return fallback;
  }

  Future<void> continueWithEmail(String email) async {
    final normalized = email.trim().toLowerCase();
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final check = await apiClient.checkAccount(normalized);
      if (check.exists && check.hasPin) {
        state = state.copyWith(
          isSubmitting: false,
          pinReadyEmail: normalized,
          clearOtpEmail: true,
        );
        return;
      }
      final cooldown = await apiClient.requestEmailOtp(
        email: normalized,
        deviceId: _deviceId,
        intendedRole: 'GATE_SECURITY',
      );
      state = state.copyWith(
        isSubmitting: false,
        otpSentToEmail: normalized,
        clearPinEmail: true,
      );
      _startResendCooldown(cooldown);
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: _extractError(
          e,
          'This email is not registered for Gate Security. Contact FUD Security Division.',
        ),
      );
    }
  }

  Future<void> requestOtpExplicit(String email) async {
    final normalized = email.trim().toLowerCase();
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final cooldown = await apiClient.requestEmailOtp(
        email: normalized,
        deviceId: _deviceId,
        intendedRole: 'GATE_SECURITY',
      );
      state = state.copyWith(
        isSubmitting: false,
        otpSentToEmail: normalized,
        clearPinEmail: true,
      );
      _startResendCooldown(cooldown);
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: _extractError(e, 'Could not send OTP to this email.'),
      );
    }
  }

  Future<void> verifyOtp(String code) async {
    final email = state.otpSentToEmail;
    if (email == null) return;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final session = await apiClient.verifyEmailOtp(
        email: email,
        code: code.trim(),
        deviceId: _deviceId,
        intendedRole: 'GATE_SECURITY',
      );
      _resendTimer?.cancel();
      state = GateAuthState(
        stage: _needsSetup(session.user)
            ? GateAuthStage.needsOfficerSetup
            : GateAuthStage.authenticated,
        user: session.user,
      );
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: _extractError(e, 'Invalid or expired OTP code.'),
      );
    }
  }

  Future<void> loginWithPin(String pin) async {
    final email = state.pinReadyEmail;
    if (email == null) return;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final session = await apiClient.loginWithPin(
        email: email,
        pin: pin.trim(),
        deviceId: _deviceId,
      );
      if (!_isAllowedRole(session.user.role)) {
        await apiClient.logout();
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: 'This account is not authorized for FUD Gate Security.',
        );
        return;
      }
      state = GateAuthState(
        stage: _needsSetup(session.user)
            ? GateAuthStage.needsOfficerSetup
            : GateAuthStage.authenticated,
        user: session.user,
      );
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: _extractError(e, 'Incorrect PIN. Try again or use Email OTP.'),
      );
    }
  }

  Future<void> completeOfficerSetup({
    required String fullName,
    required String phone,
    required String pin,
  }) async {
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      await apiClient.rawDio.patch<Map<String, dynamic>>(
        '/gate/profile',
        data: {
          'fullName': fullName.trim(),
          'phone': phone.trim(),
        },
      );
      await apiClient.setLoginPin(pin: pin.trim());
      final fresh = await apiClient.getMe();
      await tokenStorage.saveCachedUser(fresh);
      state = GateAuthState(
        stage: GateAuthStage.authenticated,
        user: fresh,
      );
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: _extractError(e, 'Could not save officer profile and PIN.'),
      );
    }
  }

  void resetEmailFlow() {
    _resendTimer?.cancel();
    state = state.copyWith(
      clearOtpEmail: true,
      clearPinEmail: true,
      resendCooldownSeconds: 0,
      clearError: true,
    );
  }

  Future<void> logout() async {
    _resendTimer?.cancel();
    await apiClient.logout();
    state = const GateAuthState(stage: GateAuthStage.unauthenticated);
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    super.dispose();
  }
}

final gateAuthProvider = StateNotifierProvider<GateAuthController, GateAuthState>((ref) {
  return GateAuthController(
    apiClient: ref.watch(fudApiClientProvider),
    tokenStorage: ref.watch(tokenStorageProvider),
  );
});

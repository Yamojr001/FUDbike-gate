import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../domain/gate_auth_controller.dart';

/// Invite-only Gate Security sign-in screen (NO self-signup).
class GateSignInScreen extends ConsumerStatefulWidget {
  const GateSignInScreen({super.key});

  @override
  ConsumerState<GateSignInScreen> createState() => _GateSignInScreenState();
}

class _GateSignInScreenState extends ConsumerState<GateSignInScreen> {
  final _emailCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(gateAuthProvider);
    final controller = ref.read(gateAuthProvider.notifier);

    return Scaffold(
      backgroundColor: FudColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.asset(
                      'assets/images/fud_logo.png',
                      package: 'fud_core',
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 44,
                        height: 44,
                        color: FudColors.primary,
                        child: const Icon(Icons.qr_code_scanner, color: Colors.white),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('FUD GATE SECURITY', style: FudTypography.titleMd()),
                      Text(
                        'Federal University Dutse • Access Control',
                        style: FudTypography.bodySm(),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text('Officer Sign In', style: FudTypography.headlineMd()),
              const SizedBox(height: 6),
              Text(
                'Invite-only access. Your email must be registered by FUD Security Division or Admin before logging in.',
                style: FudTypography.bodySm(),
              ),
              const SizedBox(height: 20),

              if (auth.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: FudColors.dangerContainer,
                    borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                    border: Border.all(color: FudColors.danger),
                  ),
                  child: Text(
                    auth.errorMessage!,
                    style: FudTypography.bodySm(color: FudColors.onDangerContainer),
                  ),
                ),
              ],

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (auth.otpSentToEmail == null && auth.pinReadyEmail == null) ...[
                        Text('Authorized Officer Email', style: FudTypography.labelMd()),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            hintText: 'officer@fud.edu.ng',
                            prefixIcon: Icon(Icons.badge_outlined, size: 18),
                          ),
                        ),
                        const SizedBox(height: 16),
                        FudPrimaryButton(
                          label: 'Continue with Email / PIN',
                          icon: Icons.arrow_forward,
                          isLoading: auth.isSubmitting,
                          onPressed: () {
                            if (_emailCtrl.text.trim().contains('@')) {
                              controller.continueWithEmail(_emailCtrl.text);
                            }
                          },
                        ),
                      ] else if (auth.pinReadyEmail != null) ...[
                        Text('Enter Your Gate PIN', style: FudTypography.labelMd()),
                        const SizedBox(height: 4),
                        Text(auth.pinReadyEmail!, style: FudTypography.bodySm()),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _pinCtrl,
                          keyboardType: TextInputType.number,
                          obscureText: true,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            labelText: '4–6 Digit PIN',
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 14),
                        FudPrimaryButton(
                          label: 'Unlock Gate App',
                          icon: Icons.lock_open,
                          isLoading: auth.isSubmitting,
                          onPressed: () => controller.loginWithPin(_pinCtrl.text),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: () => controller.requestOtpExplicit(auth.pinReadyEmail!),
                              child: const Text('Use Email OTP instead'),
                            ),
                            TextButton(
                              onPressed: controller.resetEmailFlow,
                              child: const Text('Change Email'),
                            ),
                          ],
                        ),
                      ] else ...[
                        Text('Enter 6-Digit Email OTP', style: FudTypography.labelMd()),
                        const SizedBox(height: 4),
                        Text(
                          'Code sent to ${auth.otpSentToEmail}',
                          style: FudTypography.bodySm(),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _otpCtrl,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          decoration: const InputDecoration(
                            labelText: '6-Digit Verification Code',
                            counterText: '',
                          ),
                        ),
                        const SizedBox(height: 14),
                        FudPrimaryButton(
                          label: 'Verify & Continue',
                          icon: Icons.verified_user,
                          isLoading: auth.isSubmitting,
                          onPressed: () => controller.verifyOtp(_otpCtrl.text),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            TextButton(
                              onPressed: auth.resendCooldownSeconds > 0 || auth.isSubmitting
                                  ? null
                                  : () => controller.requestOtpExplicit(auth.otpSentToEmail!),
                              child: Text(
                                auth.resendCooldownSeconds > 0
                                    ? 'Resend in ${auth.resendCooldownSeconds}s'
                                    : 'Resend OTP',
                              ),
                            ),
                            TextButton(
                              onPressed: controller.resetEmailFlow,
                              child: const Text('Change Email'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'No public sign-up is available. Contact FUD Security Division if you need access.',
                style: FudTypography.bodySm(color: FudColors.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const FudLegalFooterNotice(),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../domain/gate_auth_controller.dart';

/// First-time onboarding for an invited Gate Security Officer:
/// enter Full Name, Phone Number, and create a 4–6 digit Login PIN.
class GateSetupScreen extends ConsumerStatefulWidget {
  const GateSetupScreen({super.key});

  @override
  ConsumerState<GateSetupScreen> createState() => _GateSetupScreenState();
}

class _GateSetupScreenState extends ConsumerState<GateSetupScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _confirmPinCtrl = TextEditingController();
  String? _localError;

  @override
  void initState() {
    super.initState();
    final user = ref.read(gateAuthProvider).user;
    if (user?.fullName != null) _nameCtrl.text = user!.fullName!;
    if (user?.phone != null) _phoneCtrl.text = user!.phone!;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _pinCtrl.dispose();
    _confirmPinCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final pin = _pinCtrl.text.trim();
    final confirm = _confirmPinCtrl.text.trim();

    if (name.length < 2 || phone.length < 10) {
      setState(() => _localError = 'Enter your full name and valid phone number.');
      return;
    }
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      setState(() => _localError = 'PIN must be 4 to 6 numeric digits.');
      return;
    }
    if (pin != confirm) {
      setState(() => _localError = 'PIN confirmation does not match.');
      return;
    }

    setState(() => _localError = null);
    ref.read(gateAuthProvider.notifier).completeOfficerSetup(
          fullName: name,
          phone: phone,
          pin: pin,
        );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(gateAuthProvider);
    final error = _localError ?? auth.errorMessage;

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Text('Complete Officer Setup', style: FudTypography.headlineSm()),
        actions: [
          TextButton.icon(
            onPressed: auth.isSubmitting
                ? null
                : () => ref.read(gateAuthProvider.notifier).logout(),
            icon: const Icon(Icons.logout, size: 16, color: FudColors.danger),
            label: Text('Sign Out', style: FudTypography.labelSm(color: FudColors.danger)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (auth.user?.email != null) ...[
              Text(
                'Authorized email: ${auth.user!.email}',
                style: FudTypography.labelSm(color: FudColors.primary),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              'Enter your officer details and create a 4–6 digit PIN for fast gate shifts.',
              style: FudTypography.bodySm(),
            ),
            const SizedBox(height: 14),
            if (error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: FudColors.dangerContainer,
                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                  border: Border.all(color: FudColors.danger),
                ),
                child: Text(error, style: FudTypography.bodySm(color: FudColors.onDangerContainer)),
              ),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Full Name', style: FudTypography.labelMd()),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(hintText: 'Officer Musa Ibrahim'),
                    ),
                    const SizedBox(height: 12),
                    Text('Phone Number', style: FudTypography.labelMd()),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(hintText: '08012345678'),
                    ),
                    const SizedBox(height: 12),
                    Text('Create 4–6 Digit Login PIN', style: FudTypography.labelMd()),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _pinCtrl,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        hintText: '••••',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text('Confirm PIN', style: FudTypography.labelMd()),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _confirmPinCtrl,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 6,
                      decoration: const InputDecoration(
                        hintText: '••••',
                        counterText: '',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FudPrimaryButton(
              label: 'Save & Continue to Gate Scanner',
              icon: Icons.check_circle,
              isLoading: auth.isSubmitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

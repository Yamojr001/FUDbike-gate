import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../../auth/domain/gate_auth_controller.dart';

class GateProfileScreen extends ConsumerWidget {
  const GateProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(gateAuthProvider);
    final user = auth.user;

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(title: Text('Officer Profile', style: FudTypography.headlineSm())),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: FudColors.primaryContainer,
                    child: Text(
                      (user?.fullName ?? 'G').substring(0, 1).toUpperCase(),
                      style: FudTypography.headlineSm(color: FudColors.onPrimaryContainer),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(user?.fullName ?? 'Gate Officer', style: FudTypography.titleMd()),
                        Text(user?.email ?? '', style: FudTypography.bodySm()),
                        if (user?.phone != null)
                          Text(user!.phone!, style: FudTypography.bodySm()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          FudSecurityLoginCard(
            hasPin: user?.hasPin ?? false,
            onPinSaved: () => ref.read(gateAuthProvider.notifier).bootstrap(),
          ),
          const SizedBox(height: 14),
          const FudLegalLinksCard(),
          const SizedBox(height: 16),
          SizedBox(
            height: 44,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: FudColors.dangerContainer,
                foregroundColor: FudColors.onDangerContainer,
              ),
              onPressed: () => ref.read(gateAuthProvider.notifier).logout(),
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Sign Out'),
            ),
          ),
        ],
      ),
    );
  }
}

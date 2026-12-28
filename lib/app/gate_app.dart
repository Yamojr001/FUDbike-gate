import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import '../features/auth/domain/gate_auth_controller.dart';
import '../features/auth/presentation/gate_setup_screen.dart';
import '../features/auth/presentation/gate_sign_in_screen.dart';
import '../features/link_qr/presentation/gate_link_qr_screen.dart';
import '../features/logs/presentation/gate_logs_screen.dart';
import '../features/profile/presentation/gate_profile_screen.dart';
import '../features/scanner/presentation/gate_scanner_screen.dart';

class FudGateApp extends StatelessWidget {
  const FudGateApp({
    super.key,
    required this.config,
    this.enableSplashDelay = true,
    this.enableCamera = true,
  });

  final AppConfig config;
  final bool enableSplashDelay;
  final bool enableCamera;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: config.appName,
      debugShowCheckedModeBanner: false,
      theme: FudTheme.light(),
      home: _GateRootRouter(
        enableSplashDelay: enableSplashDelay,
        enableCamera: enableCamera,
      ),
    );
  }
}

class _GateRootRouter extends ConsumerStatefulWidget {
  const _GateRootRouter({
    required this.enableSplashDelay,
    required this.enableCamera,
  });

  final bool enableSplashDelay;
  final bool enableCamera;

  @override
  ConsumerState<_GateRootRouter> createState() => _GateRootRouterState();
}

class _GateRootRouterState extends ConsumerState<_GateRootRouter> {
  int _tabIndex = 0;
  bool _splashHoldActive = false;
  Map<String, dynamic>? _pendingLinkTag;
  StreamSubscription<List<String>>? _realtimeSub;

  @override
  void initState() {
    super.initState();
    _splashHoldActive = widget.enableSplashDelay;
    final socket = ref.read(fudSocketClientProvider);
    _realtimeSub = socket.realtimeChangedStream.listen((topics) {
      if (mounted && (topics.contains('gate-qr') || topics.contains('*'))) {
        ref.invalidate(gateLogsProvider);
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final minSplash = _splashHoldActive
          ? Future<void>.delayed(const Duration(milliseconds: 1600))
          : Future<void>.value();
      await Future.wait([
        ref.read(gateAuthProvider.notifier).bootstrap(),
        minSplash,
      ]);
      if (mounted && _splashHoldActive) {
        setState(() => _splashHoldActive = false);
      }
      if (mounted && ref.read(gateAuthProvider).stage == GateAuthStage.authenticated) {
        unawaited(ref.read(fudSocketClientProvider).connect());
      }
    });
  }

  @override
  void dispose() {
    _realtimeSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(gateAuthProvider);

    ref.listen<GateAuthStage>(
      gateAuthProvider.select((s) => s.stage),
      (prev, next) {
        if (next == GateAuthStage.authenticated && prev != GateAuthStage.authenticated) {
          unawaited(ref.read(fudSocketClientProvider).connect());
        } else if (next == GateAuthStage.unauthenticated) {
          ref.read(fudSocketClientProvider).disconnect();
        }
      },
    );

    if (_splashHoldActive || auth.stage == GateAuthStage.loading) {
      return const FudSplashScreen(
        roleLabel: 'Gate Security',
        statusMessage: 'Connecting to FUD Security Division...',
      );
    }

    return switch (auth.stage) {
      GateAuthStage.loading => const FudSplashScreen(roleLabel: 'Gate Security'),
      GateAuthStage.unauthenticated => const GateSignInScreen(),
      GateAuthStage.locked => FudQuickUnlockScreen(
          user: auth.user!,
          appRoleLabel: 'Gate Security',
          onUnlocked: () => ref.read(gateAuthProvider.notifier).completeQuickUnlock(),
          onSwitchAccount: () => ref.read(gateAuthProvider.notifier).logout(),
        ),
      GateAuthStage.needsOfficerSetup => const GateSetupScreen(),
      GateAuthStage.authenticated => Scaffold(
          body: IndexedStack(
            index: _tabIndex,
            children: [
              GateScannerScreen(
                enableCamera: widget.enableCamera,
                onLinkUnassignedTag: (tag) {
                  setState(() {
                    _pendingLinkTag = tag;
                    _tabIndex = 1;
                  });
                },
              ),
              GateLinkQrScreen(
                enableCamera: widget.enableCamera,
                preselectedTag: _pendingLinkTag,
                onPreselectedConsumed: () {
                  if (mounted) setState(() => _pendingLinkTag = null);
                },
              ),
              const GateLogsScreen(),
              const GateProfileScreen(),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            backgroundColor: FudColors.surface,
            indicatorColor: FudColors.primaryContainer,
            onDestinationSelected: (idx) {
              setState(() => _tabIndex = idx);
              if (idx == 2) {
                ref.invalidate(gateLogsProvider);
              }
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.qr_code_scanner_outlined),
                selectedIcon: Icon(Icons.qr_code_scanner, color: FudColors.primary),
                label: 'Scan',
              ),
              NavigationDestination(
                icon: Icon(Icons.link_outlined),
                selectedIcon: Icon(Icons.link, color: FudColors.primary),
                label: 'Link QR',
              ),
              NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                selectedIcon: Icon(Icons.fact_check, color: FudColors.primary),
                label: 'Gate Logs',
              ),
              NavigationDestination(
                icon: Icon(Icons.badge_outlined),
                selectedIcon: Icon(Icons.badge, color: FudColors.primary),
                label: 'Profile',
              ),
            ],
          ),
        ),
    };
  }
}

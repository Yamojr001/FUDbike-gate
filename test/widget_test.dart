import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fud_core/fud_core.dart';
import 'package:fud_gate_app/app/gate_app.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  final testConfig = AppConfig.forEnvironment(
    FudEnvironment.dev,
    baseAppName: 'FUD Gate Security',
  );

  testWidgets('FudGateApp routes unauthenticated officers to invite-only Email/PIN sign-in with no public signup',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appConfigProvider.overrideWithValue(testConfig),
          tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        ],
        child: FudGateApp(
          config: testConfig,
          enableSplashDelay: false,
          enableCamera: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Officer Sign In'), findsOneWidget);
    expect(find.text('Continue with Email / PIN'), findsOneWidget);
    expect(find.textContaining('Invite-only access'), findsOneWidget);
  });
}

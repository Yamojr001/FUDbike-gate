import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../logs/presentation/gate_logs_screen.dart';

class GateScannerScreen extends ConsumerStatefulWidget {
  const GateScannerScreen({
    super.key,
    this.enableCamera = true,
    this.onLinkUnassignedTag,
  });

  final bool enableCamera;
  final void Function(Map<String, dynamic> tag)? onLinkUnassignedTag;

  @override
  ConsumerState<GateScannerScreen> createState() => _GateScannerScreenState();
}

class _GateScannerScreenState extends ConsumerState<GateScannerScreen> {
  final _manualCodeCtrl = TextEditingController();
  MobileScannerController? _scannerCtrl;
  String _selectedGate = 'Main Gate';
  bool _verifying = false;
  bool _logging = false;
  bool _cameraActive = false;
  Map<String, dynamic>? _scanResult;
  String? _error;

  @override
  void dispose() {
    _manualCodeCtrl.dispose();
    _scannerCtrl?.dispose();
    super.dispose();
  }

  void _toggleCamera() {
    if (!widget.enableCamera) return;
    setState(() {
      _cameraActive = !_cameraActive;
      if (_cameraActive) {
        _scannerCtrl ??= MobileScannerController(
          detectionSpeed: DetectionSpeed.noDuplicates,
        );
      }
    });
  }

  Future<void> _verifyCode(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty || _verifying) return;
    setState(() {
      _verifying = true;
      _error = null;
      _cameraActive = false;
    });
    try {
      final res = await ref.read(fudApiClientProvider).rawDio.post<Map<String, dynamic>>(
        '/gate/scan',
        data: {'codeOrToken': code},
      );
      if (!mounted) return;
      setState(() {
        _scanResult = res.data;
        _verifying = false;
      });
    } catch (e) {
      String msg = 'QR sticker not found in FUD Security registry.';
      if (e is DioException && e.response?.data is Map) {
        final serverMsg = (e.response!.data as Map)['message'];
        if (serverMsg is String && serverMsg.isNotEmpty) msg = serverMsg;
      }
      if (!mounted) return;
      setState(() {
        _scanResult = null;
        _verifying = false;
        _error = msg;
      });
    }
  }

  Future<void> _logGateMovement(String direction) async {
    final tag = _scanResult?['tag'] as Map<String, dynamic>?;
    final code = tag?['code']?.toString();
    if (code == null || _logging) return;
    setState(() {
      _logging = true;
      _error = null;
    });
    try {
      await ref.read(fudApiClientProvider).rawDio.post<Map<String, dynamic>>(
        '/gate/logs',
        data: {
          'codeOrToken': code,
          'direction': direction,
          'gateName': _selectedGate,
        },
      );
      ref.invalidate(gateLogsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logged $direction at $_selectedGate ($code).')),
      );
      setState(() => _logging = false);
      await _verifyCode(code);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _logging = false;
        _error = 'Could not record gate $direction. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final apiBase = ref.watch(appConfigProvider).apiBaseUrl;
    final apiOrigin = apiBase.replaceFirst(RegExp(r'/api/v1$'), '');
    final clearance = _scanResult?['clearance']?.toString();
    final biker = _scanResult?['biker'] as Map<String, dynamic>?;
    final tag = _scanResult?['tag'] as Map<String, dynamic>?;
    final lastLog = _scanResult?['lastGateLog'] as Map<String, dynamic>?;
    final suggested = _scanResult?['suggestedDirection']?.toString() ?? 'ENTRY';

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Gate QR Scanner', style: FudTypography.headlineSm()),
            Text('Scan bike QR to verify ID & log Entry/Exit', style: FudTypography.bodySm()),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedGate,
                items: const [
                  DropdownMenuItem(value: 'Main Gate', child: Text('Main Gate')),
                  DropdownMenuItem(value: 'Gate 2', child: Text('Gate 2')),
                  DropdownMenuItem(value: 'Gate 3', child: Text('Gate 3')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _selectedGate = val);
                },
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Camera Scanner Panel
            if (_cameraActive && widget.enableCamera) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 250,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _scannerCtrl,
                        onDetect: (capture) {
                          final raw = capture.barcodes.firstOrNull?.rawValue;
                          if (raw != null && raw.isNotEmpty) {
                            _manualCodeCtrl.text = raw;
                            _verifyCode(raw);
                          }
                        },
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: FilledButton.tonalIcon(
                          onPressed: _toggleCamera,
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('Close Camera'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ] else ...[
              FudPrimaryButton(
                label: 'Open Camera QR Scanner',
                icon: Icons.qr_code_scanner,
                onPressed: _toggleCamera,
              ),
              const SizedBox(height: 12),
            ],

            // Manual Code Fallback
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _manualCodeCtrl,
                    onSubmitted: _verifyCode,
                    decoration: const InputDecoration(
                      labelText: 'Or enter printed QR Code',
                      hintText: 'FUD-QR-0001-XXXX',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _verifying ? null : () => _verifyCode(_manualCodeCtrl.text),
                    style: FilledButton.styleFrom(
                      backgroundColor: FudColors.primary,
                      foregroundColor: FudColors.onPrimary,
                    ),
                    child: const Text('Verify'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (_verifying)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: FudBikeLoader()),
              ),

            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: FudColors.dangerContainer,
                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                  border: Border.all(color: FudColors.danger),
                ),
                child: Text(
                  _error!,
                  style: FudTypography.bodySm(color: FudColors.onDangerContainer),
                ),
              ),
            ],

            // Verification Result Card
            if (_scanResult != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: clearance == 'CLEARED'
                              ? FudColors.primaryContainer
                              : FudColors.dangerContainer,
                          borderRadius: BorderRadius.circular(FudTheme.radiusSm),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              clearance == 'CLEARED' ? Icons.verified_user : Icons.gpp_bad,
                              size: 20,
                              color: clearance == 'CLEARED'
                                  ? FudColors.primary
                                  : FudColors.danger,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                clearance == 'CLEARED'
                                    ? 'CLEARED — VERIFIED FUD BIKER'
                                    : 'HOLD — ${(clearance ?? 'UNKNOWN').replaceAll('_', ' ')}',
                                style: FudTypography.labelMd(
                                  color: clearance == 'CLEARED'
                                      ? FudColors.onPrimaryContainer
                                      : FudColors.onDangerContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        biker?['fullName']?.toString() ?? 'Unassigned QR Sticker',
                        style: FudTypography.headlineSm(),
                      ),
                      Text(
                        'QR: ${tag?['code'] ?? '—'}',
                        style: FudTypography.bodySm(),
                      ),
                      if (biker == null &&
                          tag != null &&
                          tag['status']?.toString() == 'UNASSIGNED' &&
                          widget.onLinkUnassignedTag != null) ...[
                        const SizedBox(height: 12),
                        FudPrimaryButton(
                          label: 'Link This QR Sticker to a Biker',
                          icon: Icons.link,
                          onPressed: () =>
                              widget.onLinkUnassignedTag!(Map<String, dynamic>.from(tag)),
                        ),
                      ],
                      if (biker != null) ...[
                        const Divider(height: 20),
                        _InfoRow('Bike Plate No.', biker['plateNumber']?.toString() ?? '—'),
                        _InfoRow('Security Badge', biker['securityBadgeNo']?.toString() ?? '—'),
                        _InfoRow('Phone Number', biker['phone']?.toString() ?? '—'),
                        _InfoRow('NIN / ID No.', biker['ninNumber']?.toString() ?? '—'),
                        _InfoRow(
                          'Rating & Rides',
                          '★ ${biker['ratingAvg'] ?? '5.0'} (${biker['completedTripsCount'] ?? 0} trips)',
                        ),
                        if (lastLog != null)
                          _InfoRow(
                            'Last Gate Log',
                            '${lastLog['direction']} • ${lastLog['gateName']}',
                          ),
                        const SizedBox(height: 10),
                        if (biker['ninPhotoUrl'] != null || biker['papersPhotoUrl'] != null)
                          Row(
                            children: [
                              if (biker['ninPhotoUrl'] != null)
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('ID Photo', style: FudTypography.labelSm()),
                                      const SizedBox(height: 4),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          '$apiOrigin${biker['ninPhotoUrl']}',
                                          height: 110,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const SizedBox(
                                            height: 60,
                                            child: Center(child: Text('Photo unavailable')),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (biker['ninPhotoUrl'] != null && biker['papersPhotoUrl'] != null)
                                const SizedBox(width: 10),
                              if (biker['papersPhotoUrl'] != null)
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('Bike Papers', style: FudTypography.labelSm()),
                                      const SizedBox(height: 4),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.network(
                                          '$apiOrigin${biker['papersPhotoUrl']}',
                                          height: 110,
                                          width: double.infinity,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const SizedBox(
                                            height: 60,
                                            child: Center(child: Text('Photo unavailable')),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        const SizedBox(height: 14),
                        if (tag?['status'] == 'ASSIGNED')
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _logging ? null : () => _logGateMovement('ENTRY'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: suggested == 'ENTRY'
                                        ? FudColors.primary
                                        : FudColors.surfaceVariant,
                                    foregroundColor: suggested == 'ENTRY'
                                        ? FudColors.onPrimary
                                        : FudColors.onSurface,
                                    minimumSize: const Size(0, 48),
                                  ),
                                  icon: const Icon(Icons.login, size: 18),
                                  label: const Text('Log ENTRY'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _logging ? null : () => _logGateMovement('EXIT'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: suggested == 'EXIT'
                                        ? FudColors.accent
                                        : FudColors.surfaceVariant,
                                    foregroundColor: suggested == 'EXIT'
                                        ? FudColors.onAccent
                                        : FudColors.onSurface,
                                    minimumSize: const Size(0, 48),
                                  ),
                                  icon: const Icon(Icons.logout, size: 18),
                                  label: const Text('Log EXIT'),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: FudTypography.bodySm()),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: FudTypography.labelMd(),
            ),
          ),
        ],
      ),
    );
  }
}

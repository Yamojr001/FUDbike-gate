import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class GateLinkQrScreen extends ConsumerStatefulWidget {
  const GateLinkQrScreen({
    super.key,
    this.enableCamera = true,
    this.preselectedTag,
    this.onPreselectedConsumed,
  });

  final bool enableCamera;
  final Map<String, dynamic>? preselectedTag;
  final VoidCallback? onPreselectedConsumed;

  @override
  ConsumerState<GateLinkQrScreen> createState() => _GateLinkQrScreenState();
}

class _GateLinkQrScreenState extends ConsumerState<GateLinkQrScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  List<Map<String, dynamic>> _unassignedTags = const [];
  Map<String, dynamic>? _selectedTag;
  bool _loadingTags = true;

  List<Map<String, dynamic>> _bikers = const [];
  Map<String, dynamic>? _selectedBiker;
  bool _searchingBikers = false;

  bool _scanningSticker = false;
  bool _linking = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    if (widget.preselectedTag != null) {
      _selectedTag = widget.preselectedTag;
    }
    _loadUnassignedTags();
    _searchBikers('');
  }

  @override
  void didUpdateWidget(covariant GateLinkQrScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preselectedTag != null &&
        widget.preselectedTag?['id'] != oldWidget.preselectedTag?['id']) {
      setState(() {
        _selectedTag = widget.preselectedTag;
        _notice = 'Selected scanned sticker ${widget.preselectedTag?['code'] ?? ''}. Choose the biker below to link.';
        _error = null;
      });
      widget.onPreselectedConsumed?.call();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadUnassignedTags() async {
    setState(() => _loadingTags = true);
    try {
      final api = ref.read(fudApiClientProvider);
      final res = await api.rawDio.get<Map<String, dynamic>>('/admin/qr-tags?status=UNASSIGNED');
      final raw = (res.data?['tags'] as List<dynamic>?) ?? const [];
      if (!mounted) return;
      setState(() {
        _unassignedTags = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loadingTags = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingTags = false);
    }
  }

  Future<void> _searchBikers(String query) async {
    setState(() => _searchingBikers = true);
    try {
      final api = ref.read(fudApiClientProvider);
      final res = await api.rawDio.get<List<dynamic>>(
        '/admin/bikers/search',
        queryParameters: {'q': query.trim()},
      );
      if (!mounted) return;
      setState(() {
        _bikers = (res.data ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _searchingBikers = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _searchingBikers = false);
    }
  }

  Future<void> _lookupScannedSticker(String rawCode) async {
    final trimmed = rawCode.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _scanningSticker = false;
      _error = null;
      _notice = null;
    });
    try {
      final api = ref.read(fudApiClientProvider);
      final res = await api.rawDio.post<Map<String, dynamic>>(
        '/gate/scan',
        data: {'codeOrToken': trimmed},
      );
      final tag = res.data?['tag'];
      if (tag is! Map) {
        setState(() => _error = 'QR code not recognized as an official FUD BIKE sticker.');
        return;
      }
      final tagMap = Map<String, dynamic>.from(tag);
      if (tagMap['status'] != 'UNASSIGNED') {
        setState(() => _error = 'Sticker ${tagMap['code']} is already ${tagMap['status']}.');
        return;
      }
      setState(() {
        _selectedTag = tagMap;
        _notice = 'Sticker ${tagMap['code']} scanned and ready to link.';
      });
    } catch (e) {
      String msg = 'Could not verify scanned QR sticker.';
      if (e is DioException && e.response?.data is Map) {
        final raw = (e.response!.data as Map)['message'];
        if (raw is String && raw.isNotEmpty) msg = raw;
      }
      setState(() => _error = msg);
    }
  }

  Future<void> _linkQrToBiker() async {
    final tag = _selectedTag;
    final biker = _selectedBiker;
    if (tag == null || biker == null) return;

    final hasExisting = biker['activeQrTag'] != null;
    if (hasExisting) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace Existing QR Sticker?'),
          content: Text(
            '${biker['fullName'] ?? 'This biker'} already has an active QR sticker. '
            'Linking ${tag['code']} will revoke the old sticker and assign the new one.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: FilledButton.styleFrom(backgroundColor: FudColors.primary),
              child: const Text('Replace & Link'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() {
      _linking = true;
      _error = null;
      _notice = null;
    });

    try {
      final api = ref.read(fudApiClientProvider);
      final res = await api.rawDio.post<Map<String, dynamic>>(
        '/admin/qr-tags/${tag['id']}/assign',
        data: {
          'bikerUserId': biker['id'],
          'replaceExisting': hasExisting,
        },
      );
      final linkedCode = res.data?['code']?.toString() ?? tag['code']?.toString() ?? 'QR';
      if (!mounted) return;
      setState(() {
        _linking = false;
        _selectedTag = null;
        _selectedBiker = null;
        _notice =
            'Linked $linkedCode to ${biker['fullName'] ?? 'Biker'} (${biker['plateNumber'] ?? 'No plate'}).';
      });
      await Future.wait([
        _loadUnassignedTags(),
        _searchBikers(_searchCtrl.text),
      ]);
    } catch (e) {
      String msg = 'Could not link QR sticker.';
      if (e is DioException && e.response?.data is Map) {
        final raw = (e.response!.data as Map)['message'];
        if (raw is String && raw.isNotEmpty) msg = raw;
      }
      if (!mounted) return;
      setState(() {
        _linking = false;
        _error = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Text('Link QR to Biker', style: FudTypography.headlineSm()),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _loadUnassignedTags();
              _searchBikers(_searchCtrl.text);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            _loadUnassignedTags(),
            _searchBikers(_searchCtrl.text),
          ]);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_notice != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: FudColors.primaryContainer,
                  borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                  border: Border.all(color: FudColors.primary),
                ),
                child: Text(
                  _notice!,
                  style: FudTypography.bodySm(color: FudColors.onPrimaryContainer),
                ),
              ),
            ],
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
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

            // Step 1: Select or Scan Unassigned QR Sticker
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('1. Choose Unassigned QR Sticker', style: FudTypography.labelMd()),
                        if (widget.enableCamera)
                          TextButton.icon(
                            onPressed: () =>
                                setState(() => _scanningSticker = !_scanningSticker),
                            icon: Icon(
                              _scanningSticker ? Icons.close : Icons.qr_code_scanner,
                              size: 16,
                              color: FudColors.primary,
                            ),
                            label: Text(
                              _scanningSticker ? 'Close Camera' : 'Scan Sticker',
                              style: FudTypography.labelSm(color: FudColors.primary),
                            ),
                          ),
                      ],
                    ),
                    if (_scanningSticker && widget.enableCamera) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(FudTheme.radiusMd),
                        child: SizedBox(
                          height: 190,
                          child: MobileScanner(
                            onDetect: (capture) {
                              for (final barcode in capture.barcodes) {
                                final raw = barcode.rawValue;
                                if (raw != null && raw.trim().isNotEmpty) {
                                  _lookupScannedSticker(raw);
                                  break;
                                }
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    if (_selectedTag != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: FudColors.primaryContainer,
                          borderRadius: BorderRadius.circular(FudTheme.radiusSm),
                          border: Border.all(color: FudColors.primary),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.qr_code_2, color: FudColors.primary, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _selectedTag!['code']?.toString() ?? 'Selected QR',
                                    style: FudTypography.labelMd(
                                      color: FudColors.onPrimaryContainer,
                                    ),
                                  ),
                                  Text(
                                    'Unassigned sticker ready to link',
                                    style: FudTypography.bodySm(
                                      color: FudColors.onPrimaryContainer,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => setState(() => _selectedTag = null),
                            ),
                          ],
                        ),
                      )
                    else if (_loadingTags)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(minHeight: 2),
                      )
                    else if (_unassignedTags.isEmpty)
                      Text(
                        'No unassigned QR stickers available. Generate a batch in the Admin Portal first.',
                        style: FudTypography.bodySm(),
                      )
                    else
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(
                          labelText: 'Pick an unassigned QR sticker',
                        ),
                        items: _unassignedTags
                            .map(
                              (t) => DropdownMenuItem<String>(
                                value: t['id']?.toString(),
                                child: Text(
                                  '${t['code']} (${t['batchCode'] ?? 'Batch'})',
                                  style: FudTypography.bodyMd(),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id == null) return;
                          final found = _unassignedTags.firstWhere(
                            (t) => t['id']?.toString() == id,
                          );
                          setState(() => _selectedTag = found);
                        },
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Step 2: Search & Select Biker
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '2. Search Biker (Name, Phone, Plate, NIN, or Badge)',
                      style: FudTypography.labelMd(),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _searchCtrl,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Sadiq, JGW-412-QA, 080...',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) {
                        _searchDebounce?.cancel();
                        _searchDebounce = Timer(
                          const Duration(milliseconds: 280),
                          () => _searchBikers(value),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    if (_searchingBikers)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    else if (_bikers.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'No matching bikers found.',
                          style: FudTypography.bodySm(),
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      ..._bikers.take(15).map((biker) {
                        final isSelected = _selectedBiker?['id'] == biker['id'];
                        final activeTag = biker['activeQrTag'];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? FudColors.primaryContainer.withValues(alpha: 0.65)
                                : FudColors.background,
                            borderRadius: BorderRadius.circular(FudTheme.radiusSm),
                            border: Border.all(
                              color: isSelected ? FudColors.primary : FudColors.outlineVariant,
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: ListTile(
                            dense: true,
                            onTap: () => setState(() => _selectedBiker = biker),
                            leading: Icon(
                              isSelected ? Icons.check_circle : Icons.two_wheeler,
                              color: isSelected ? FudColors.primary : FudColors.onSurfaceVariant,
                            ),
                            title: Text(
                              biker['fullName']?.toString() ?? biker['email']?.toString() ?? 'Biker',
                              style: FudTypography.labelMd(),
                            ),
                            subtitle: Text(
                              'Plate: ${biker['plateNumber'] ?? '—'} • ${biker['phone'] ?? 'No phone'}'
                              '${activeTag is Map ? ' • Linked: ${activeTag['code']}' : ''}',
                              style: FudTypography.bodySm(),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Step 3: Link Action CTA
            FudPrimaryButton(
              label: _selectedTag != null && _selectedBiker != null
                  ? 'Link ${_selectedTag!['code']} to ${_selectedBiker!['fullName'] ?? 'Biker'}'
                  : 'Select QR Sticker & Biker to Link',
              icon: Icons.link,
              isLoading: _linking,
              onPressed: (_selectedTag != null && _selectedBiker != null && !_linking)
                  ? _linkQrToBiker
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

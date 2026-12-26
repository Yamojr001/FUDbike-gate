import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fud_core/fud_core.dart';

final gateLogsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final res = await ref.watch(fudApiClientProvider).rawDio.get<Map<String, dynamic>>(
        '/gate/logs?limit=60',
      );
  return res.data ?? const {};
});

class GateLogsScreen extends ConsumerWidget {
  const GateLogsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(gateLogsProvider);

    return Scaffold(
      backgroundColor: FudColors.background,
      appBar: AppBar(
        title: Text('Gate Entry & Exit Logs', style: FudTypography.headlineSm()),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(gateLogsProvider),
          ),
        ],
      ),
      body: logsAsync.when(
        loading: () => const FudStateView.loading(message: 'Loading campus gate logs...'),
        error: (_, _) => FudStateView.error(
          message: 'Could not load gate logs.',
          onRetry: () => ref.invalidate(gateLogsProvider),
        ),
        data: (data) {
          final summary = (data['summary'] as Map<String, dynamic>?) ?? const {};
          final logs = (data['logs'] as List<dynamic>?) ?? const [];

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(gateLogsProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SummaryBox(
                        label: 'Inside Now',
                        value: '${summary['currentlyInsideCount'] ?? 0}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SummaryBox(
                        label: 'Entries Today',
                        value: '${summary['entriesToday'] ?? 0}',
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SummaryBox(
                        label: 'Exits Today',
                        value: '${summary['exitsToday'] ?? 0}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (logs.isEmpty)
                  const FudStateView.empty(
                    title: 'No gate logs yet',
                    message: 'Scan a bike QR sticker on the Scanner tab to log campus entries and exits.',
                  )
                else
                  ...logs.map((raw) {
                    final item = raw as Map<String, dynamic>;
                    final isEntry = item['direction'] == 'ENTRY';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isEntry
                              ? FudColors.primaryContainer
                              : FudColors.warningContainer,
                          child: Icon(
                            isEntry ? Icons.login : Icons.logout,
                            size: 18,
                            color: isEntry ? FudColors.primary : FudColors.onWarningContainer,
                          ),
                        ),
                        title: Text(
                          '${item['bikerName'] ?? 'Biker'} • ${item['plateNumber'] ?? '—'}',
                          style: FudTypography.labelMd(),
                        ),
                        subtitle: Text(
                          '${item['direction']} at ${item['gateName']} • ${item['qrCode']}',
                          style: FudTypography.bodySm(),
                        ),
                        trailing: Text(
                          (item['scannedAt']?.toString() ?? '').length >= 16
                              ? item['scannedAt'].toString().substring(11, 16)
                              : '',
                          style: FudTypography.labelSm(),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SummaryBox extends StatelessWidget {
  const _SummaryBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FudColors.surface,
        borderRadius: BorderRadius.circular(FudTheme.radiusMd),
        border: Border.all(color: FudColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: FudTypography.bodySm()),
          const SizedBox(height: 4),
          Text(value, style: FudTypography.metricMd(color: FudColors.primary)),
        ],
      ),
    );
  }
}

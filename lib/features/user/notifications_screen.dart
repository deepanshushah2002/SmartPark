import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';

/// Live list of this user's notifications (Supabase realtime stream).
final notificationsProvider = StreamProvider.autoDispose<List<AppNotification>>((ref) {
  ref.watch(sessionProvider);
  return ref.watch(repoProvider).notificationsStream();
});

IconData _icon(String type) {
  switch (type) {
    case 'booking':
      return Icons.confirmation_number_outlined;
    case 'payment':
      return Icons.payments_outlined;
    case 'cancel':
      return Icons.cancel_outlined;
    case 'reminder':
      return Icons.alarm;
    case 'ending':
      return Icons.hourglass_bottom;
    case 'checkin':
      return Icons.login;
    case 'checkout':
      return Icons.logout;
    default:
      return Icons.notifications_outlined;
  }
}

Color _color(String type) {
  switch (type) {
    case 'cancel':
      return C.error;
    case 'reminder':
    case 'ending':
      return C.warningDot;
    case 'payment':
    case 'checkout':
      return C.successDot;
    default:
      return C.secondary;
  }
}

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(notificationsProvider);
    final unread = async.valueOrNull?.where((n) => !n.isRead).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () async {
                try {
                  await ref.read(repoProvider).markAllRead();
                } catch (e) {
                  if (context.mounted) toast(context, errMsg(e), error: true);
                }
              },
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: AsyncBody<List<AppNotification>>(
        value: async,
        onRetry: () => ref.invalidate(notificationsProvider),
        builder: (items) {
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_none,
              title: 'No notifications yet',
              message: 'Booking, payment and parking reminders will appear here.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final n = items[i];
              final c = _color(n.type);
              return AppCard(
                color: n.isRead ? C.card : C.surfaceLow,
                onTap: n.isRead ? null : () => ref.read(repoProvider).markRead(n.id),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: c.withValues(alpha: 0.14), shape: BoxShape.circle),
                    child: Icon(_icon(n.type), color: c, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(n.title, style: T.label())),
                        if (!n.isRead) Container(width: 8, height: 8, decoration: const BoxDecoration(color: C.secondary, shape: BoxShape.circle)),
                      ]),
                      const SizedBox(height: 2),
                      Text(n.body, style: T.body(C.onSurfaceVariant)),
                      const SizedBox(height: 4),
                      Text(fmtDT(n.createdAt), style: T.small()),
                    ]),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}

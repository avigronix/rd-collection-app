import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/avatar.dart';
import '../../widgets/paginated_list.dart';
import '../../widgets/states.dart';
import 'messages_controller.dart';

/// "Message baaki": tabs (Sab / Jama / Reminder / Edited ...), sabse pehla bada card (preview), neeche agle message.
class MessagesView extends GetView<MessagesController> {
  const MessagesView({super.key});

  static const _labels = {
    null: S.groupSab, 'jama': S.groupJama, 'reminder': S.groupReminder, 'edited': S.groupEdited,
    'post_office': S.groupPo, 'account': S.groupAccount,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: Obx(() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text(S.messagesTitle),
                Text(S.messagesSub(controller.counts['sab'] ?? 0),
                    style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400)),
              ])),
          actions: [
            IconButton(
              key: const ValueKey('make-reminders'),
              tooltip: S.reminderBanao,
              icon: const Icon(Icons.notification_add_outlined),
              onPressed: () async {
                if (await confirmDialog(context, S.reminderConfirm)) controller.makeReminders();
              },
            ),
          ],
        ),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList();
          if (controller.error.value.isNotEmpty && controller.items.isEmpty) {
            return ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          final list = controller.items;
          return PaginatedList(
            header: _header(),
            itemCount: list.isEmpty ? 1 : list.length + 1,
            hasMore: controller.hasMore.value,
            onLoadMore: () => controller.loadItems(more: true),
            onRefresh: controller.load,
            itemBuilder: (c, i) {
              if (list.isEmpty) return const EmptyState(text: S.noMessages, icon: Icons.mark_chat_read_outlined);
              if (i == 0) return _FirstCard(list.first);
              if (i == list.length) return const _Footer();
              return _Row(list[i], first: i == 1);
            },
          );
        }),
      );

  Widget _header() => SizedBox(
        height: 44,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final g in MessagesController.groups)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text('${_labels[g]} ${controller.counts[g ?? 'sab'] ?? 0}'),
                selected: controller.group.value == g,
                onSelected: (_) => controller.setGroup(g),
              ),
            ),
        ]),
      );
}

class _ChannelChip extends StatelessWidget {
  const _ChannelChip(this.channel);

  final String channel;

  @override
  Widget build(BuildContext context) => channel == 'sms'
      ? StatusChip(S.channelLabel(channel))
      : StatusChip.success(S.channelLabel(channel));
}

/// Sabse pehla message: poora text + bada "WhatsApp pe bhejo" + "Chhodo".
class _FirstCard extends GetView<MessagesController> {
  const _FirstCard(this.m);

  final Map<String, dynamic> m;

  @override
  Widget build(BuildContext context) {
    final name = (m['customer_name'] ?? '').toString();
    final channel = m['channel'].toString();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Avatar(initials: name.isEmpty ? '?' : name.split(' ').where((e) => e.isNotEmpty).map((e) => e[0]).take(2).join().toUpperCase()),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: Theme.of(context).textTheme.titleMedium),
                Text('${m['mobile'] ?? ''} · ${m['type_label'] ?? ''}', style: const TextStyle(color: AppColors.muted)),
              ]),
            ),
            _ChannelChip(channel),
          ]),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.messageBubble, borderRadius: BorderRadius.circular(14)),
            child: Text(m['text'].toString(), style: const TextStyle(fontSize: 15, height: 1.4)),
          ),
          const SizedBox(height: 12),
          Obx(() => Row(children: [
                Expanded(
                  flex: 3,
                  child: FilledButton.icon(
                    key: ValueKey('send-${m['id']}'),
                    style: FilledButton.styleFrom(backgroundColor: channel == 'sms' ? AppColors.text : AppColors.whatsapp),
                    onPressed: controller.busy.value ? null : () => controller.send(m),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(S.sendOn(channel)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    key: ValueKey('skip-${m['id']}'),
                    onPressed: controller.busy.value ? null : () => controller.skip(m),
                    child: const Text(S.chhodo),
                  ),
                ),
              ])),
        ]),
      ),
    );
  }
}

/// Agla message: naam + kis cheez ka + channel + bhejo button.
class _Row extends GetView<MessagesController> {
  const _Row(this.m, {required this.first});

  final Map<String, dynamic> m;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final channel = m['channel'].toString();
    final edited = m['type'] == 'entry_edit';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (first)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
          child: Text(S.agleMessage.toUpperCase(), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
        ),
      Card(
        child: ListTile(
          title: Row(children: [
            Flexible(child: Text((m['customer_name'] ?? '').toString(), overflow: TextOverflow.ellipsis)),
            if (edited) ...[
              const SizedBox(width: 6),
              const StatusChip(S.edited, bg: AppColors.editedChip, fg: AppColors.editedText),
            ],
          ]),
          subtitle: Text(m['text'].toString(), maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            _ChannelChip(channel),
            const SizedBox(width: 8),
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: channel == 'sms' ? AppColors.text : AppColors.whatsapp),
              onPressed: () => controller.send(m),
              icon: const Icon(Icons.send_outlined),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(12),
        child: Text(S.freeNote, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      );
}

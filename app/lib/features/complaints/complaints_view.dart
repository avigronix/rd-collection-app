import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/pager_list.dart';
import 'complaints_controller.dart';

/// Admin: shikayat list + "Jawab do".
class ComplaintsView extends GetView<ComplaintsController> {
  const ComplaintsView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.complaints)),
        body: PagerList(
          pager: controller.list,
          empty: S.noComplaints,
          header: Obx(() => SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'open', label: Text(S.tabOpen)),
                  ButtonSegment(value: 'resolved', label: Text(S.tabResolved)),
                ],
                selected: {controller.status.value},
                onSelectionChanged: (s) => controller.setStatus(s.first),
              )),
          itemBuilder: (c, r) => Card(
            child: ListTile(
              title: Text('${r['customer_name'] ?? ''} · ${Fmt.timeOrDate(DateTime.parse(r['created_at'].toString()))}'),
              subtitle: Text([r['text'], if (r['reply'] != null) S.reply(r['reply'].toString())].join('\n')),
              trailing: r['status'] == 'open'
                  ? TextButton(
                      onPressed: () async {
                        final text = await askText(c, S.replyLabel, minLength: 2);
                        if (text != null) await controller.reply(r, text);
                      },
                      child: const Text(S.replyBtn),
                    )
                  : r['reply_link'] != null
                  ? IconButton(
                      key: ValueKey('reply-send-${r['id']}'),
                      tooltip: S.replySend,
                      icon: const Icon(Icons.send, color: AppColors.whatsapp),
                      onPressed: () => controller.sendReply(r),
                    )
                  : const Icon(Icons.check_circle, color: AppColors.successText),
            ),
          ),
        ),
      );
}

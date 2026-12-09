import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/states.dart';
import 'settings_controller.dart';

/// Settings: har line par tap => badlo (turant save). Switch => turant save.
class SettingsView extends GetView<SettingsController> {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.settings)),
        body: Obx(() {
          final d = controller.data.value;
          if (d == null) {
            return controller.error.value.isEmpty
                ? const SkeletonList()
                : ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            Card(
              child: Column(children: [
                _text(context, S.upiId, 'owner_upi_id', d, help: S.upiIdHelp),
                _text(context, S.payeeName, 'payee_name', d, help: S.payeeNameHelp),
                ListTile(
                  title: const Text(S.statementPassword),
                  isThreeLine: true,
                  subtitle: Text('${d['statement_password_saved'] == true ? S.passwordSaved : S.passwordNotSaved}\n'
                      '${S.statementPasswordHelp}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (d['statement_password_saved'] == true)
                      TextButton(
                        onPressed: () => controller.save({'statement_password': ''}),
                        child: const Text(S.removeLabel, style: TextStyle(color: AppColors.dangerText)),
                      ),
                    TextButton(
                      onPressed: () async {
                        final pw = await askText(context, S.statementPassword, secret: true);
                        if (pw != null) controller.save({'statement_password': pw});
                      },
                      child: const Text(S.changeLabel),
                    ),
                  ]),
                ),
              ]),
            ),
            Card(
              child: Column(children: [
                SwitchListTile.adaptive(
                  key: const ValueKey('skip-sundays'),
                  title: const Text(S.sundayChhodo),
                  subtitle: const Text(S.sundayHelp),
                  value: d['skip_sundays'] == true,
                  onChanged: (v) async {
                    if (await confirmDialog(context, S.sundayConfirm)) controller.save({'skip_sundays': v});
                  },
                ),
                _number(context, S.claimDays, 'claim_alert_days', d, help: S.claimDaysHelp),
                _number(context, S.graceDays, 'grace_days', d, help: S.graceDaysHelp),
                SwitchListTile.adaptive(
                  title: const Text(S.timeAlert),
                  subtitle: const Text(S.timeAlertHelp),
                  value: d['time_alert_on'] == true,
                  onChanged: (v) => controller.save({'time_alert_on': v}),
                ),
                if (d['time_alert_on'] == true) _number(context, S.timeMinutes, 'time_alert_minutes', d),
              ]),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 6),
              child: Text(S.templates, style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
            ),
            for (final t in controller.templates)
              Card(
                child: ListTile(
                  title: Row(children: [
                    Flexible(child: Text(t['label'].toString())),
                    const SizedBox(width: 6),
                    t['is_default'] == true ? const StatusChip(S.templateDefault) : const StatusChip.warn(S.templateCustom),
                  ]),
                  subtitle: Text(t['text'].toString(), maxLines: 3, overflow: TextOverflow.ellipsis),
                  trailing: t['is_default'] == true
                      ? null
                      : IconButton(
                          tooltip: S.resetDefault,
                          icon: const Icon(Icons.restore),
                          onPressed: () async {
                            if (await confirmDialog(context, S.resetDefault)) {
                              controller.save({'templates': {t['type']: null}});
                            }
                          },
                        ),
                  onTap: () => _template(context, t),
                ),
              ),
          ]);
        }),
      );

  Widget _text(BuildContext context, String label, String key, Map<String, dynamic> d, {String? help}) => ListTile(
        title: Text(label),
        isThreeLine: help != null,
        subtitle: Text.rich(TextSpan(children: [
          TextSpan(
              text: (d[key] ?? '').toString().isEmpty ? S.notFilled : d[key].toString(),
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: (d[key] ?? '').toString().isEmpty ? AppColors.dangerText : AppColors.text)),
          if (help != null) TextSpan(text: '\n$help'),
        ])),
        trailing: const Icon(Icons.edit_outlined),
        onTap: () async {
          final v = await askText(context, label, initial: (d[key] ?? '').toString(), minLength: 2);
          if (v != null) controller.save({key: v});
        },
      );

  Widget _number(BuildContext context, String label, String key, Map<String, dynamic> d, {String? help}) =>
      ListTile(
        title: Text(label),
        subtitle: help == null ? null : Text(help),
        trailing: Text('${d[key]}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        onTap: () async {
          final v = await askText(context, label, initial: '${d[key]}', money: true);
          final n = int.tryParse(v ?? '');
          if (n != null) controller.save({key: n});
        },
      );

  Future<void> _template(BuildContext context, Map<String, dynamic> t) async {
    final help = S.placeholdersHelp((t['placeholders'] as List).map((p) => '{$p}').join(' '));
    final text = await askText(context, t['label'].toString(), initial: t['text'].toString(), help: help, maxLines: 6, minLength: 5);
    if (text != null) await controller.save({'templates': {t['type']: text}});
  }
}

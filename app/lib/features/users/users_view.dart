import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/avatar.dart';
import '../../widgets/pager_list.dart';
import '../../widgets/states.dart';
import 'users_controller.dart';

/// Admin: vasuli wale. Har vasuli wala ek alag card: naam + status, phone ki sync jaankari, 2 saaf button.
class UsersView extends GetView<UsersController> {
  const UsersView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.users)),
        body: PagerList(
          pager: controller.collectors,
          empty: S.noUsers,
          itemBuilder: (c, u) => Padding(padding: const EdgeInsets.only(bottom: 4), child: _UserCard(u)),
        ),
        floatingActionButton: FloatingActionButton.extended(
          key: const ValueKey('add-collector'),
          onPressed: () => _add(context),
          icon: const Icon(Icons.person_add_alt),
          label: const Text(S.addCollector),
        ),
      );

  Future<void> _add(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const _AddCollectorSheet(),
      );
}

class _UserCard extends GetView<UsersController> {
  const _UserCard(this.u);

  final Map<String, dynamic> u;

  @override
  Widget build(BuildContext context) {
    final active = u['active'] == true;
    final name = u['name'].toString();
    final synced = u['last_sync_at'];
    final pending = (u['sync_pending'] as int?) ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // 1. Kaun + status
          Row(children: [
            Avatar(initials: name[0].toUpperCase()),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                Text(u['mobile'].toString(), style: const TextStyle(color: AppColors.muted)),
              ]),
            ),
            active ? const StatusChip.success(S.userActive) : const StatusChip.danger(S.blocked),
          ]),
          // 2. Phone ki sync jaankari
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(children: [
              Icon(Icons.sync, size: 18, color: pending > 0 ? AppColors.cash : AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  synced == null
                      ? S.phoneNeverSynced
                      : '${S.lastSync(Fmt.timeOrDate(DateTime.parse(synced.toString())))} · ${S.phonePending(pending)}',
                  style: TextStyle(color: pending > 0 ? AppColors.cashChipText : AppColors.muted, fontSize: 13),
                ),
              ),
            ]),
          ),
          const Divider(height: 1),
          // 3. Kaam
          Row(children: [
            Expanded(
              child: TextButton.icon(
                key: ValueKey('password-${u['id']}'),
                onPressed: () async {
                  final pw = await askText(context, S.resetPassword, hint: S.passwordLabel, minLength: 6, secret: true);
                  if (pw != null) controller.resetPassword(u, pw);
                },
                icon: const Icon(Icons.key_outlined),
                label: const Text(S.resetPassword),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                key: ValueKey('block-${u['id']}'),
                style: TextButton.styleFrom(foregroundColor: active ? AppColors.dangerText : AppColors.successText),
                onPressed: () async {
                  // phone me sync baaki entry: block ke baad server par nahi aa payengi (pehle sync karwa lein)
                  final ask = active
                      ? S.blockConfirm(name) + (pending > 0 ? '\n\n${S.blockPendingWarn(pending)}' : '')
                      : S.unblockConfirm(name);
                  if (await confirmDialog(context, ask, yes: active ? S.blockUser : S.unblockUser)) {
                    controller.setBlocked(u, active);
                  }
                },
                icon: Icon(active ? Icons.block : Icons.check_circle_outline),
                label: Text(active ? S.blockUser : S.unblockUser),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Naya vasuli wala: ek hi form (naam, mobile, password).
class _AddCollectorSheet extends StatefulWidget {
  const _AddCollectorSheet();

  @override
  State<_AddCollectorSheet> createState() => _AddCollectorSheetState();
}

class _AddCollectorSheetState extends State<_AddCollectorSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final ok = await Get.find<UsersController>().addCollector(_name.text.trim(), _mobile.text.trim(), _password.text);
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text(S.addCollector, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text(S.collectorHelp, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('new-name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: S.nameLabel, prefixIcon: Icon(Icons.person_outline)),
              validator: (v) => (v ?? '').trim().length < 2 ? S.nameLabel : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('new-mobile'),
              controller: _mobile,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
              decoration: const InputDecoration(labelText: S.mobile, prefixIcon: Icon(Icons.phone_outlined)),
              validator: (v) => (v ?? '').length != 10 ? S.mobileWrong : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('new-password'),
              controller: _password,
              decoration: const InputDecoration(labelText: S.passwordLabel, prefixIcon: Icon(Icons.lock_outline)),
              validator: (v) => (v ?? '').length < 6 ? S.passwordLabel : null,
            ),
            const SizedBox(height: 20),
            Obx(() => FilledButton(
                  key: const ValueKey('save-collector'),
                  onPressed: Get.find<UsersController>().busy.value ? null : _save,
                  child: const Text(S.save),
                )),
          ]),
        ),
      );
}

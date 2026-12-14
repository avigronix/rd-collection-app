import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/states.dart';
import 'account_form_controller.dart';

/// RD account form: mahina/roz amount, tareekhein, PO no., kisht pehle jama; badalne me status + wajah.
class AccountFormView extends GetView<AccountFormController> {
  const AccountFormView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(controller.isEdit ? S.editAccountTitle : S.newAccountTitle)),
    body: Obx(() {
      if (!controller.ready.value) {
        return controller.error.value.isEmpty
            ? const SkeletonList(count: 5, height: 56)
            : ErrorState(message: controller.error.value, onRetry: controller.load);
      }
      return _form(context);
    }),
    bottomNavigationBar: Obx(
      () => !controller.ready.value
          ? const SizedBox.shrink()
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (controller.error.value.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          controller.error.value,
                          key: const ValueKey('form-error'),
                          style: const TextStyle(color: AppColors.dangerText),
                        ),
                      ),
                    LoadingButton(label: S.save, loading: controller.saving.value, onPressed: controller.save),
                  ],
                ),
              ),
            ),
    ),
  );

  Widget _form(BuildContext context) {
    final errs = controller.fieldErrors;
    const gap = SizedBox(height: 12);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _money(controller.monthly, S.monthly, 'monthly', errs['monthly']),
        gap,
        _money(controller.daily, S.daily, 'daily', errs['daily']),
        if (controller.warning.value.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(controller.warning.value, style: const TextStyle(color: AppColors.cashChipText)),
          ),
        gap,
        _date(context, S.openingDate, controller.opening.value, (d) => controller.setOpening(d!)),
        gap,
        _date(
          context,
          S.maturityDate,
          controller.maturity.value,
          (d) => controller.maturity.value = d,
          hint: controller.isEdit ? null : S.maturityAuto,
          clearable: !controller.isEdit,
        ),
        gap,
        _text(controller.poNo, S.poAccountNo, 'po', error: errs['po'], keyboard: TextInputType.number, digits: 12),
        gap,
        _text(controller.aslaas, S.aslaasNo, 'aslaas'),
        gap,
        _text(controller.holder, S.holderName, 'holder', helper: S.holderHelp),
        gap,
        _text(controller.postOffice, S.postOfficeName, 'post-office'),
        gap,
        gap,
        _oldAccount(),
        if (controller.isEdit) ...[
          gap,
          DropdownButtonFormField<String>(
            key: const ValueKey('status'),
            initialValue: controller.status.value,
            isExpanded: true,
            decoration: const InputDecoration(labelText: S.status),
            items: const [
              DropdownMenuItem(value: 'active', child: Text(S.statusActive)),
              DropdownMenuItem(value: 'discontinued', child: Text(S.statusDiscontinuedLong)),
              DropdownMenuItem(value: 'matured', child: Text(S.statusMaturedLong)),
              DropdownMenuItem(value: 'closed', child: Text(S.statusClosedLong)),
            ],
            onChanged: (v) => controller.status.value = v!,
          ),
          gap,
          _text(controller.reason, S.reason, 'reason', lines: 2),
        ],
      ],
    );
  }

  /// "Purana khata hai?" switch — on karne par hi "kitni kisht jama" dikhta hai (naye khate me galti na ho).
  Widget _oldAccount() => Container(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
    decoration: AppDecor.tint(AppColors.amber),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile.adaptive(
          key: const ValueKey('old-switch'),
          contentPadding: EdgeInsets.zero,
          title: const Text(S.oldAccountSwitch, style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text(S.oldAccountSwitchInfo),
          value: controller.oldAccount.value,
          onChanged: (v) => controller.oldAccount.value = v,
        ),
        if (controller.oldAccount.value)
          _text(
            controller.oldInst,
            S.oldInstallments,
            'old',
            error: controller.fieldErrors['old'],
            keyboard: TextInputType.number,
            digits: 2,
            helper: S.oldInstallmentsInfo,
          ),
        if (controller.oldAccount.value && !controller.isEdit) ...[
          const SizedBox(height: 8),
          _money(controller.openingJama, S.openingJama, 'opening-jama', controller.fieldErrors['opening_jama']),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(S.openingJamaInfo, style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.info_outline, size: 18, color: AppColors.amber),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                S.entryStartsFrom(Fmt.date(controller.entryFrom)),
                key: const ValueKey('entry-from'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _money(TextEditingController c, String label, String key, String? error) => TextField(
    key: ValueKey(key),
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
    decoration: InputDecoration(labelText: label, errorText: error, prefixText: '₹ '),
  );

  Widget _text(
    TextEditingController c,
    String label,
    String key, {
    String? error,
    TextInputType? keyboard,
    int? digits,
    int lines = 1,
    String? helper,
  }) => TextField(
    key: ValueKey(key),
    controller: c,
    keyboardType: keyboard,
    maxLines: lines,
    inputFormatters: digits == null
        ? null
        : [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(digits)],
    decoration: InputDecoration(labelText: label, errorText: error, helperText: helper, helperMaxLines: 2),
  );

  Widget _date(
    BuildContext context,
    String label,
    DateTime? value,
    ValueChanged<DateTime?> onPick, {
    String? hint,
    bool clearable = false,
  }) => InkWell(
    key: ValueKey(label),
    borderRadius: BorderRadius.circular(14),
    onTap: () async {
      final now = Fmt.todayIndia();
      final d = await showDatePicker(
        context: context,
        initialDate: value ?? now,
        firstDate: DateTime(now.year - 10),
        lastDate: DateTime(now.year + 10),
        helpText: S.pickDate,
      );
      if (d != null) onPick(d);
    },
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        suffixIcon: clearable && value != null
            ? IconButton(icon: const Icon(Icons.close), onPressed: () => onPick(null))
            : const Icon(Icons.calendar_today_outlined),
      ),
      child: Text(value == null ? '—' : Fmt.date(value)),
    ),
  );
}

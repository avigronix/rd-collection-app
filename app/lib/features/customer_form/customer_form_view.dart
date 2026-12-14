import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/states.dart';
import 'customer_form_controller.dart';

/// Customer form. Upar "Aadhaar scan" (camera), phir saari jaankari, neeche Save.
class CustomerFormView extends GetView<CustomerFormController> {
  const CustomerFormView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(controller.isEdit ? S.editCustomerTitle : S.newCustomerTitle)),
        body: Obx(() {
          if (!controller.ready.value) {
            return controller.error.value.isEmpty
                ? const SkeletonList(count: 5, height: 56)
                : ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          return _form(context);
        }),
        bottomNavigationBar: Obx(() => !controller.ready.value
            ? const SizedBox.shrink()
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (controller.error.value.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(controller.error.value,
                            key: const ValueKey('form-error'), style: const TextStyle(color: AppColors.dangerText)),
                      ),
                    LoadingButton(label: S.save, loading: controller.saving.value, onPressed: controller.save),
                  ]),
                ),
              )),
      );

  Widget _form(BuildContext context) {
    final errs = controller.fieldErrors;
    const gap = SizedBox(height: 12);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            OutlinedButton.icon(
              key: const ValueKey('aadhaar-scan'),
              onPressed: controller.scanning.value ? null : controller.scanAadhaar,
              icon: controller.scanning.value
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator.adaptive(strokeWidth: 2))
                  : const Icon(Icons.document_scanner_outlined),
              label: const Text(S.aadhaarScan),
            ),
            const SizedBox(height: 6),
            Text(S.aadhaarScanInfo, style: Theme.of(context).textTheme.bodySmall),
            if (controller.scanNote.value.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(controller.scanNote.value, style: const TextStyle(color: AppColors.cashChipText)),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 16),
      // kram client ke kehne par (Aadhaar card jaisa): Naam -> Janm tithi -> Aadhaar -> Pata -> Mobile. Gaon nahi.
      _field(controller.name, S.name, key: 'name', error: errs['name'], caps: TextCapitalization.words),
      gap,
      _dob(context),
      gap,
      _field(controller.aadhaar4, S.aadhaarLast4,
          key: 'aadhaar4', error: errs['aadhaar'], digits: 4, keyboard: TextInputType.number, prefix: 'XXXX XXXX '),
      gap,
      _field(controller.address, S.address, key: 'address', lines: 5, minLines: 3, keyboard: TextInputType.multiline),
      gap,
      _field(controller.mobile, S.mobileOptional,
          key: 'mobile', error: errs['mobile'], digits: 10, keyboard: TextInputType.phone),
      gap,
      if (controller.isAdmin) ...[
      DropdownButtonFormField<int?>(
        key: const ValueKey('collector'),
        initialValue: controller.collectorId.value,
        isExpanded: true,
        decoration: const InputDecoration(labelText: S.collector),
        items: [
          const DropdownMenuItem<int?>(value: null, child: Text(S.noCollector)),
          for (final u in controller.collectors)
            DropdownMenuItem<int?>(value: u['id'] as int, child: Text(u['name'] as String)),
        ],
        onChanged: (v) => controller.collectorId.value = v,
      ),
      gap,
      ],
      const Text(S.messageChannel, style: TextStyle(color: AppColors.muted)),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'whatsapp', label: Text(S.whatsapp)),
          ButtonSegment(value: 'sms', label: Text(S.sms)),
        ],
        selected: {controller.channel.value},
        onSelectionChanged: (v) => controller.channel.value = v.first,
      ),
      gap,
      _choice(S.passbookWith, controller.passbookWith, const [S.ownerPaas, S.customerPaas]),
      gap,
      _choice(S.sbStatus, controller.sbStatus, const [S.hai, S.nahi]),
      if (controller.sbStatus.value == S.hai) ...[
        gap,
        _field(controller.sbNo, S.sbNo, key: 'sbno', keyboard: TextInputType.number),
        gap,
        _choice(S.sbPassbookWith, controller.sbPassbookWith, const [S.ownerPaas, S.customerPaas]),
      ],
      gap,
      _field(controller.notes, '${S.notes} ${S.optional}', key: 'notes', lines: 2),
    ]);
  }

  Widget _field(TextEditingController c, String label,
          {required String key,
          String? error,
          int? digits,
          TextInputType? keyboard,
          int lines = 1,
          int? minLines,
          String? prefix,
          TextCapitalization caps = TextCapitalization.none}) =>
      TextField(
        key: ValueKey(key),
        controller: c,
        keyboardType: keyboard,
        maxLines: lines,
        minLines: minLines,
        textCapitalization: caps,
        inputFormatters: digits == null
            ? null
            : [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(digits)],
        decoration: InputDecoration(labelText: label, errorText: error, prefixText: prefix),
      );

  /// Janm tithi: tap => calendar; X => hatao.
  Widget _dob(BuildContext context) {
    final d = controller.dob.value;
    return InkWell(
      key: const ValueKey('dob'),
      borderRadius: BorderRadius.circular(14),
      onTap: () async {
        final today = Fmt.todayIndia();
        final picked = await showDatePicker(
          context: context,
          initialDate: d ?? DateTime(today.year - 30),
          firstDate: DateTime(1900),
          lastDate: today,
          initialEntryMode: DatePickerEntryMode.input, // seedha tareekh likh sakein (DD-MM-YYYY)
          helpText: S.dob,
        );
        if (picked != null) controller.dob.value = picked;
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: '${S.dob} ${S.optional}',
          suffixIcon: d == null
              ? const Icon(Icons.calendar_today_outlined)
              : IconButton(icon: const Icon(Icons.close), onPressed: () => controller.dob.value = null),
        ),
        child: Text(d == null ? '—' : Fmt.date(d)),
      ),
    );
  }

  /// Khaali / option1 / option2 (purani value bhi dikhe).
  Widget _choice(String label, Rxn<String> value, List<String> options) {
    final all = [...options, if (value.value != null && !options.contains(value.value)) value.value!];
    return DropdownButtonFormField<String?>(
      key: ValueKey(label),
      initialValue: value.value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('—')),
        for (final o in all) DropdownMenuItem<String?>(value: o, child: Text(o)),
      ],
      onChanged: (v) => value.value = v,
    );
  }
}

import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/avatar.dart';
import '../../widgets/paginated_list.dart';
import '../../widgets/pick_account.dart';
import '../../widgets/search_field.dart';
import '../../widgets/states.dart';
import '../../widgets/sync_badge.dart';
import 'customers_controller.dart';

/// Customer list (admin ka Customer tab; A5 me vasuli wale ke liye bhi).
class CustomersView extends GetView<CustomersController> {
  const CustomersView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.customers), actions: [
          if (controller.isAdmin)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                key: const ValueKey('new-customer'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: controller.addNew,
                icon: const Icon(Icons.add),
                label: const Text(S.newCustomer),
              ),
            ),
        ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SearchField(
              controller: controller.search,
              hint: S.searchCustomer,
              onChanged: (v) => controller.query.value = v,
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 2, 16, 4),
            child: Align(alignment: Alignment.centerLeft, child: SyncBadge()),
          ),
          Expanded(child: Obx(_list)),
        ]),
      );

  Widget _list() {
    final rows = controller.rows;
    if (!controller.loaded.value || (rows.isEmpty && controller.sync.busy.value)) return const SkeletonList();
    if (rows.isEmpty) {
      return RefreshIndicator.adaptive(
        onRefresh: controller.refreshFromServer,
        child: ListView(children: [
          EmptyState(
            text: controller.query.value.isEmpty ? S.noCustomers : S.noSearchResult,
            icon: Icons.people_outline,
          ),
        ]),
      );
    }
    return PaginatedList(
      itemCount: rows.length,
      hasMore: controller.hasMore.value,
      onLoadMore: () => controller.load(more: true),
      onRefresh: controller.refreshFromServer,
      itemBuilder: (c, i) => _CustomerTile(
        row: rows[i],
        onTap: () => controller.open(rows[i].customer),
        onEntry: () async {
          final list = await controller.entryAccounts(rows[i].customer);
          if (!c.mounted) return;
          final a = await pickAccount(c, list);
          if (a != null) await controller.newEntry(a);
        },
      ),
    );
  }
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({required this.row, required this.onTap, required this.onEntry});

  final CustomerRow row;
  final VoidCallback onTap;
  final VoidCallback onEntry;

  @override
  Widget build(BuildContext context) {
    final c = row.customer;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Avatar(initials: c.initials),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(c.shortLine,
                    style: const TextStyle(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              StatusChip(S.rdCount(row.accounts)),
              if (row.baakiPaise > 0) ...[
                const SizedBox(height: 4),
                Text(S.baaki(Fmt.rupees(Fmt.paiseToText(row.baakiPaise))),
                    style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w600, fontSize: 13)),
              ],
              if (row.accounts > 0) ...[
                const SizedBox(height: 6),
                EntryButton(onPressed: onEntry),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

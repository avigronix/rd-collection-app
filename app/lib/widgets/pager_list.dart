import 'package:get/get.dart';

import '../core/server_pager.dart';
import '../core/ui.dart';
import 'paginated_list.dart';
import 'states.dart';

/// ServerPager ki list: load ho raha => skeleton, galti => retry, khaali => empty text, warna rows (20-20).
class PagerList extends StatelessWidget {
  const PagerList({super.key, required this.pager, required this.itemBuilder, required this.empty, this.header});

  final ServerPager pager;
  final Widget Function(BuildContext, Map<String, dynamic>) itemBuilder;
  final String empty;
  final Widget? header;

  @override
  Widget build(BuildContext context) => Obx(() {
        if (pager.loading.value) return const SkeletonList();
        if (pager.error.value.isNotEmpty && pager.items.isEmpty) {
          return ErrorState(message: pager.error.value, onRetry: pager.load);
        }
        final list = pager.items;
        return PaginatedList(
          header: header,
          itemCount: list.isEmpty ? 1 : list.length,
          hasMore: pager.hasMore.value,
          onLoadMore: () => pager.load(more: true),
          onRefresh: pager.load,
          itemBuilder: (c, i) => list.isEmpty ? EmptyState(text: empty) : itemBuilder(c, list[i]),
        );
      });
}

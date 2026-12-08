import '../core/strings.dart';
import '../core/ui.dart';

/// Lambi list: sirf dikhne wali rows banti hain; neeche pahunchte hi agle 20 (loadMore).
/// Kheencho = refresh.
class PaginatedList extends StatelessWidget {
  const PaginatedList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.hasMore,
    required this.onLoadMore,
    required this.onRefresh,
    this.header,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 24),
  });

  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;
  final bool hasMore;
  final VoidCallback onLoadMore;
  final Future<void> Function() onRefresh;
  final Widget? header;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final extra = (header == null ? 0 : 1) + (hasMore ? 1 : 0);
    return RefreshIndicator.adaptive(
      onRefresh: onRefresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (hasMore && n.metrics.extentAfter < 300) onLoadMore();
          return false;
        },
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: padding,
          itemCount: itemCount + extra,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (c, i) {
            if (header != null) {
              if (i == 0) return header!;
              i--;
            }
            if (i < itemCount) return itemBuilder(c, i);
            return TextButton(onPressed: onLoadMore, child: const Text(S.loadMore));
          },
        ),
      ),
    );
  }
}

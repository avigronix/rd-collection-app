import '../core/brand.dart';
import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Mahine ke din (server ka /month ya phone ka core/hisaab.dart): Poora / Adhoora (aadha hara-aadha laal) /
/// Chhoota / Aage; aaj = mota hara ghera; bindu = is entry se bhara.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({super.key, required this.days, this.onTapDay});

  final List<Map<String, dynamic>> days;
  final ValueChanged<Map<String, dynamic>>? onTapDay;

  static Color colorOf(String status) => switch (status) {
        'poora' => AppColors.dayPoora,
        'adhoora' => AppColors.dayPoora,
        'chhoota' => AppColors.dayChhoota,
        'aage' => AppColors.dayAage,
        _ => AppColors.card,
      };

  /// Adhoora din: upar-baayan hara, neeche-daayan laal.
  static const halfHalf = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppColors.dayPoora, AppColors.dayPoora, AppColors.dayChhoota, AppColors.dayChhoota],
    stops: [0, 0.5, 0.5, 1],
  );

  @override
  Widget build(BuildContext context) => Column(children: [
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          children: [
            for (final d in days)
              _Day(day: d, onTap: onTapDay == null ? null : () => onTapDay!(d)),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 14, runSpacing: 6, children: [
          _Legend(AppColors.dayPoora, S.poora),
          _Legend(AppColors.dayAdhoora, S.adhoora, gradient: halfHalf),
          _Legend(AppColors.dayChhoota, S.chhoota),
          _Legend(AppColors.dayAage, S.aage),
          if (days.any((d) => (Fmt.toPaise('${d['online'] ?? 0}') ?? 0) > 0))
            const _Legend(AppColors.onlineChip, S.onlineAndaza),
        ]),
      ]);
}

class _Day extends StatelessWidget {
  const _Day({required this.day, this.onTap});

  final Map<String, dynamic> day;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final today = day['is_today'] == true;
    final isNew = day['new'] == true; // is entry se bhara (Nayi Entry ka live calendar)
    final status = day['status'] as String? ?? '';
    // "Online diya" ka andaza (statement baaki): halka neela — pakka jama nahi
    final online = status != 'poora' && (Fmt.toPaise('${day['online'] ?? 0}') ?? 0) > 0;
    final date = DateTime.parse(day['date'] as String);
    final radius = BorderRadius.circular(10);
    return InkWell(
      borderRadius: radius,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: online ? AppColors.onlineChip : MonthCalendar.colorOf(status),
          // adhoora: aadha hara (jitna aaya) / aadha laal (baaki)
          gradient: status == 'adhoora' && !online ? MonthCalendar.halfHalf : null,
          borderRadius: radius,
          border: today
              ? Border.all(color: Brand.primary, width: 2.5)
              : online
              ? Border.all(color: AppColors.online.withValues(alpha: 0.5))
              : status == 'no_due'
                  ? Border.all(color: AppColors.border)
                  : null,
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('${date.day}',
              style: TextStyle(
                fontWeight: today ? FontWeight.w900 : FontWeight.w700,
                color: status == 'aage' || status == 'no_due' ? AppColors.muted : AppColors.text,
              )),
          if (isNew)
            Container(
              key: const ValueKey('new-day'),
              width: 6,
              height: 6,
              decoration: const BoxDecoration(color: Brand.primaryDark, shape: BoxShape.circle),
            ),
        ]),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label, {this.gradient});

  final Color color;
  final String label;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, gradient: gradient, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
      ]);
}

import '../core/brand.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Mahine ke din (server ka /month jawab): Poora / Adhoora / Chhoota / Aage, aaj gaadha hara.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({super.key, required this.days, this.onTapDay});

  final List<Map<String, dynamic>> days;
  final ValueChanged<Map<String, dynamic>>? onTapDay;

  static Color colorOf(String status) => switch (status) {
        'poora' => AppColors.dayPoora,
        'adhoora' => AppColors.dayAdhoora,
        'chhoota' => AppColors.dayChhoota,
        'aage' => AppColors.dayAage,
        _ => AppColors.card,
      };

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
        const Wrap(spacing: 14, runSpacing: 6, children: [
          _Legend(AppColors.dayPoora, S.poora),
          _Legend(AppColors.dayAdhoora, S.adhoora),
          _Legend(AppColors.dayChhoota, S.chhoota),
          _Legend(AppColors.dayAage, S.aage),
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
    final status = day['status'] as String? ?? '';
    final date = DateTime.parse(day['date'] as String);
    return Material(
      color: today ? Brand.primary : MonthCalendar.colorOf(status),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: status == 'no_due' && !today ? const BorderSide(color: AppColors.border) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Center(
          child: Text('${date.day}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: today ? Colors.white : (status == 'aage' || status == 'no_due' ? AppColors.muted : AppColors.text),
              )),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
      ]);
}

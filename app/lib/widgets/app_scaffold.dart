import 'package:get/get.dart';

import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../services/sync_service.dart';

/// Ek tab: naam, icon, aur screen (pehli baar kholne par hi banti hai).
class ShellTab {
  const ShellTab(this.label, this.icon, this.build);

  final String label;
  final IconData icon;
  final Widget Function() build;
}

/// Role ka ghar: neeche tabs (bottom nav). Har tab sirf tab bante hai jab pehli baar khule.
class AppScaffold extends StatefulWidget {
  const AppScaffold({super.key, required this.tabs, this.initial = 0, this.autoSync = false});

  final List<ShellTab> tabs;
  final int initial;
  final bool autoSync; // admin / vasuli wala: khulte hi sync + net aane par sync

  @override
  State<AppScaffold> createState() => _AppScaffoldState();

  /// Doosra tab kholo (jaise Dashboard se "Online aaya" => Online tab).
  static void goTo(int index) => _AppScaffoldState._current?._select(index);
}

class _AppScaffoldState extends State<AppScaffold> {
  late int index = widget.initial;
  final _built = <int, Widget>{};

  static _AppScaffoldState? _current;

  void _select(int i) => setState(() => index = i);

  @override
  void initState() {
    super.initState();
    _current = this;
    // pehla frame dikhne ke baad (app tez khule)
    if (widget.autoSync) WidgetsBinding.instance.addPostFrameCallback((_) => Get.find<SyncService>().startForHome());
  }

  @override
  void dispose() {
    if (_current == this) _current = null;
    if (widget.autoSync) Get.find<SyncService>().stopAuto();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _built[index] ??= widget.tabs[index].build();
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: [for (var i = 0; i < widget.tabs.length; i++) _built[i] ?? const SizedBox.shrink()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        backgroundColor: AppColors.card,
        indicatorColor: AppColors.brandSoft,
        onDestinationSelected: _select,
        destinations: [
          for (final t in widget.tabs) NavigationDestination(icon: Icon(t.icon), label: t.label),
        ],
      ),
    );
  }
}

/// Jo tab abhi bana nahi.
class ComingSoon extends StatelessWidget {
  const ComingSoon({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: Text(S.comingSoon, style: TextStyle(color: AppColors.muted))),
      );
}

import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_metrics.dart';

class AppPage extends StatelessWidget {
  const AppPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppMetrics.maxContentWidth),
        child: child,
      ),
    );
  }
}

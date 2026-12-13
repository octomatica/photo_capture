import 'package:flutter/widgets.dart';

/// Exposes [id] to end-to-end tools that read the platform accessibility tree (Maestro): it becomes
/// `resource-id` on Android and `accessibilityIdentifier` on iOS. A copy of the host app's
/// `TestId`, so the ids its flows use stay the same.
class TestId extends StatelessWidget {
  final String id;
  final Widget child;

  const TestId(this.id, {super.key, required this.child});

  @override
  Widget build(BuildContext context) => Semantics(identifier: id, container: true, child: child);
}

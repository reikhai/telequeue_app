import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/widgets.dart';

/// The iPhone's loading wheel, on every phone.
class Spinner extends StatelessWidget {
  const Spinner({super.key, this.radius = 14, this.color});
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: CupertinoActivityIndicator(radius: radius, color: color),
  );
}

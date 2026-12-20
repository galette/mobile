import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The dark card that holds what matters most, with the biscuit in its corner.
class GaletteCard extends StatelessWidget {
  const GaletteCard({super.key, required this.child});

  static const height = 220.0;

  final Widget child;

  static BoxDecoration decoration(Brightness brightness) => BoxDecoration(
    color: brightness == Brightness.dark
        ? const Color(0xFF303437)
        : GaletteColors.ink,
    borderRadius: BorderRadius.circular(20),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: decoration(Theme.of(context).brightness),
      child: Stack(
        children: [
          const PositionedDirectional(
            top: -44,
            end: -36,
            child: Image(
              image: AssetImage('assets/biscuit.png'),
              width: 156,
              height: 156,
              excludeFromSemantics: true,
            ),
          ),
          Container(
            constraints: const BoxConstraints(minHeight: height),
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            child: child,
          ),
        ],
      ),
    );
  }
}

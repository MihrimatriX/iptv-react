import 'package:material_ui/material_ui.dart';

/// Gradient tile with a title's initials, for channels, films and series
/// without artwork. Fills its parent.
class Monogram extends StatelessWidget {
  const Monogram({super.key, required this.name, required this.fontSize});

  final String name;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    // String.hashCode isn't stable across runs; this keeps colors consistent.
    final hue =
        (name.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0x7fffffff) % 360)
            .toDouble();
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            HSLColor.fromAHSL(1, hue, 0.6, 0.45).toColor(),
            HSLColor.fromAHSL(1, (hue + 40) % 360, 0.65, 0.3).toColor(),
          ],
        ),
      ),
      child: Center(
        child: Text(
          initials,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: fontSize,
            letterSpacing: -0.5,
          ),
        ),
      ),
    );
  }
}

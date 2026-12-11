import 'package:material_ui/material_ui.dart';

import '../theme/palette.dart';
import '../theme/theme.dart';

/// A number with its name above and notes below.
class Figure extends StatelessWidget {
  const Figure(this.label, this.value, this.notes, {super.key, this.color});

  final String label;
  final String value;
  final List<String> notes;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = ChaPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: minchoStyle(
            p.ink,
            fontSize: 14,
            weight: FontWeight.w600,
            letterSpacing: 1,
          ),
        ),
        const Spacer(),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: monoStyle(
              color ?? p.text,
              fontSize: 26,
              weight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(height: 2),
        for (final note in notes)
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: color ?? p.textMuted),
          ),
      ],
    );
  }
}

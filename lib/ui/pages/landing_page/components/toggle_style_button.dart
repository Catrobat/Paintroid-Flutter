import 'package:flutter/material.dart';
import 'package:paintroid/ui/shared/icon_svg.dart';
import 'package:paintroid/ui/theme/data/paintroid_theme.dart';

class ToggleStyleButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String mode;

  /// Shown instead of [label], which is then only read by screen readers.
  final String? iconPath;

  const ToggleStyleButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.mode,
    this.iconPath,
  });

  @override
  Widget build(BuildContext context) {
    TextStyle style = TextStyle(
      fontWeight: FontWeight.bold,
      color: selected ? Colors.white : Colors.black,
    );

    if (selected && mode == 'U') {
      style = style.copyWith(decoration: TextDecoration.underline);
    }
    
    if (selected && mode == 'I') {
      style = style.copyWith(fontStyle: FontStyle.italic);
    }

    return Material(
      color: selected
          ? PaintroidTheme.of(context).primaryColor
          : PaintroidTheme.of(context).onSurfaceColor,
      shape:
          const CircleBorder(side: BorderSide(color: Colors.black, width: 1.0)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Semantics(
          button: true,
          toggled: selected,
          label: iconPath == null ? null : label,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Center(
              child: iconPath == null
                  ? Text(
                      label,
                      style: style,
                    )
                  : IconSvg(
                      path: iconPath!,
                      width: 24,
                      height: 24,
                      color: style.color,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

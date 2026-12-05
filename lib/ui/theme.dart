// Visual: monocromatico escuro, uma cor de acento, bordas de 1px, Inter.
import 'package:flutter/material.dart';

class C {
  static const bg = Color(0xFF0A0A0A);
  static const surface = Color(0xFF121212);
  static const raised = Color(0xFF1A1A1A);
  static const line = Color(0xFF262626);
  static const lineStrong = Color(0xFF3A3A3A);
  static const text = Color(0xFFF5F5F5);
  static const muted = Color(0xFF8F8F8F);
  static const dim = Color(0xFF5C5C5C);
  static const accent = Color(0xFF4ADE80);
  static const accentDim = Color(0xFF1F4D30);
  static const warn = Color(0xFFE5A23A);
}

const kFont = 'Inter';

TextStyle t(double size, {FontWeight w = FontWeight.w500, Color c = C.text, double? ls, double? h}) =>
    TextStyle(
      fontFamily: kFont,
      fontSize: size,
      fontWeight: w,
      color: c,
      letterSpacing: ls ?? (size >= 16 ? -0.4 : -0.1),
      height: h,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: kFont,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      surface: C.surface,
      primary: C.text,
      onPrimary: C.bg,
      secondary: C.accent,
      outline: C.line,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: kFont, bodyColor: C.text, displayColor: C.text),
    dividerColor: C.line,
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: C.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: t(14, c: C.dim),
      labelStyle: t(13, c: C.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.muted),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? C.bg : C.muted),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? C.text : C.raised,
      ),
      trackOutlineColor: WidgetStateProperty.all(C.line),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: C.raised,
      contentTextStyle: t(13),
      behavior: SnackBarBehavior.floating,
      width: 380,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: C.line),
      ),
    ),
  );
}

/// Botao com borda de 1px. [on] preenche (estado ligado). [primary] e o
/// botao principal em tinta solida.
class Btn extends StatelessWidget {
  final String? label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool on;
  final bool primary;
  final bool accent;
  final double height;
  final double? width;
  final double fontSize;
  const Btn({
    super.key,
    this.label,
    this.icon,
    this.onTap,
    this.on = false,
    this.primary = false,
    this.accent = false,
    this.height = 36,
    this.width,
    this.fontSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    Color bg = Colors.transparent;
    Color fg = enabled ? C.text : C.dim;
    Color border = C.line;
    if (primary) {
      bg = enabled ? C.text : C.raised;
      fg = enabled ? C.bg : C.dim;
      border = bg;
    } else if (on) {
      bg = accent ? C.accent : C.text;
      fg = C.bg;
      border = bg;
    }
    return Semantics(
      button: true,
      selected: on,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          height: height,
          width: width,
          padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: border, width: 1),
          ),
          child: Center(
            widthFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) Icon(icon, size: 16, color: fg),
                if (icon != null && label != null) const SizedBox(width: 6),
                if (label != null)
                  Flexible(
                    child: Text(
                      label!,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      style: t(fontSize, w: FontWeight.w600, c: fg),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Linha discreta de estado: icone pequeno e texto cinza.
class StatusLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const StatusLine(this.icon, this.text, {super.key, this.color = C.muted});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 13, color: color),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: t(12, c: color),
        ),
      ),
    ],
  );
}

class Dot extends StatelessWidget {
  final Color color;
  const Dot(this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Folha de baixo com o mesmo estilo (sem sombra colorida).
Future<T?> showSheet<T>(
  BuildContext context,
  Widget Function(BuildContext) builder, {
  bool dismissible = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isDismissible: dismissible,
    enableDrag: dismissible,
    isScrollControlled: true,
    backgroundColor: C.surface,
    barrierColor: Colors.black54,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      side: BorderSide(color: C.line),
    ),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.92),
        child: PopScope(canPop: dismissible, child: builder(ctx)),
      ),
    ),
  );
}

class SheetHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  const SheetHeader(this.title, {super.key, this.subtitle, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 16, 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: t(17, w: FontWeight.w600)),
              if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: t(12, c: C.muted))],
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

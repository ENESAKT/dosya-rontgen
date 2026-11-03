// Design tokens and shared widgets, mirrored from docs/design/ekran.html.
import 'package:flutter/material.dart';

class C {
  static const paper = Color(0xFFF3F1EC);
  static const card = Colors.white;
  static const ink = Color(0xFF15222C);
  static const dim = Color(0xFF5C6973);
  static const line = Color(0xFFDEDAD1);
  static const soft = Color(0xFFECE9E2);
  static const film = Color(0xFF0F1C26);
  static const film2 = Color(0xFF1A2C3A);
  static const bone = Color(0xFFCFE6EC);
  static const boneDim = Color(0xFF8FA9B3);
  static const scan = Color(0xFFE8A53A);
  static const red = Color(0xFFB3301E);
  static const redBg = Color(0xFFF8E5E0);
  static const amber = Color(0xFFA8700A);
  static const amberBg = Color(0xFFFAEFD3);
  static const calm = Color(0xFF2B6A7F);
  static const calmBg = Color(0xFFDFEDF1);
  static const filmLine = Color(0xFF2D4454);
}

const monoFamily = 'Menlo';
const monoFallback = ['monospace', 'RobotoMono', 'Courier'];

TextStyle mono(
  double size, {
  Color color = C.ink,
  FontWeight? weight,
  double? height,
}) => TextStyle(
  fontFamily: monoFamily,
  fontFamilyFallback: monoFallback,
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: height,
);

TextStyle txt(
  double size, {
  Color color = C.ink,
  FontWeight weight = FontWeight.w400,
  double? height,
  double? spacing,
}) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: weight,
  height: height,
  letterSpacing: spacing,
);

ThemeData buildTheme() => ThemeData(
  useMaterial3: true,
  scaffoldBackgroundColor: C.paper,
  colorScheme: ColorScheme.fromSeed(seedColor: C.film, surface: C.paper),
  splashFactory: NoSplash.splashFactory,
  highlightColor: Colors.transparent,
  dividerColor: C.line,
  textTheme: ThemeData.light().textTheme.apply(
    bodyColor: C.ink,
    displayColor: C.ink,
  ),
);

String trUpper(String s) =>
    s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

/// Small mono caption in capitals, e.g. "SON TARAMALAR".
class Lab extends StatelessWidget {
  const Lab(this.text, {super.key, this.dark = false});
  final String text;
  final bool dark;
  @override
  Widget build(BuildContext context) => Text(
    trUpper(text),
    style: mono(
      11,
      color: dark ? C.boneDim : C.dim,
      weight: FontWeight.w600,
    ).copyWith(letterSpacing: 0.9),
  );
}

enum Tone { red, amber, calm, neutral, film }

class ToneColors {
  const ToneColors(this.fg, this.bg);
  final Color fg, bg;
}

ToneColors toneColors(Tone t) => switch (t) {
  Tone.red => const ToneColors(C.red, C.redBg),
  Tone.amber => const ToneColors(C.amber, C.amberBg),
  Tone.calm => const ToneColors(C.calm, C.calmBg),
  Tone.film => const ToneColors(C.bone, C.film),
  Tone.neutral => const ToneColors(C.ink, C.soft),
};

class Pill extends StatelessWidget {
  const Pill(
    this.text, {
    super.key,
    this.tone = Tone.neutral,
    this.icon,
    this.height = 26,
  });
  final String text;
  final Tone tone;
  final IconData? icon;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = toneColors(tone);
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: c.bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: c.fg),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: txt(12, color: c.fg, weight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class Dot extends StatelessWidget {
  const Dot(this.color, {super.key});
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = C.card,
    this.border = C.line,
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final Color color, border;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: border),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

enum BtnKind { primary, accent, ghost, danger }

class Btn extends StatelessWidget {
  const Btn(
    this.label, {
    super.key,
    this.onTap,
    this.kind = BtnKind.primary,
    this.icon,
    this.small = false,
    this.dark = false,
  });
  final String label;
  final VoidCallback? onTap;
  final BtnKind kind;
  final IconData? icon;
  final bool small, dark;
  @override
  Widget build(BuildContext context) {
    final (bg, fg, side) = switch (kind) {
      BtnKind.primary => (C.film, C.bone, Colors.transparent),
      BtnKind.accent => (C.scan, const Color(0xFF1B1304), Colors.transparent),
      BtnKind.danger => (C.red, Colors.white, Colors.transparent),
      BtnKind.ghost => (
        Colors.transparent,
        dark ? C.bone : C.ink,
        dark ? C.filmLine : C.line,
      ),
    };
    return SizedBox(
      width: small ? null : double.infinity,
      height: small ? 40 : 52,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(small ? 12 : 14),
          side: BorderSide(color: side, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 22, color: fg),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: txt(
                      small ? 14 : 16,
                      color: fg,
                      weight: FontWeight.w700,
                    ),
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

/// Page scaffold with a top bar (back + title) and scrollable body plus optional pinned footer.
class Page extends StatelessWidget {
  const Page({
    super.key,
    required this.title,
    required this.children,
    this.footer,
    this.actions,
    this.back = true,
    this.dark = false,
    this.bar = true,
    this.onBack,
  });
  final String title;
  final List<Widget> children;
  final Widget? footer;
  final List<Widget>? actions;
  final bool back, dark, bar;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) {
    final fg = dark ? C.bone : C.ink;
    return Scaffold(
      backgroundColor: dark ? C.film : C.paper,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (bar)
              SizedBox(
                height: 52,
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    if (back)
                      IconButton(
                        onPressed:
                            onBack ?? () => Navigator.of(context).maybePop(),
                        icon: Icon(
                          Icons.chevron_left_rounded,
                          size: 30,
                          color: fg,
                        ),
                      )
                    else
                      const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: txt(17, weight: FontWeight.w700, color: fg),
                      ),
                    ),
                    ...?actions,
                    const SizedBox(width: 12),
                  ],
                ),
              ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: children,
              ),
            ),
            if (footer != null)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  12 + MediaQuery.of(context).padding.bottom,
                ),
                child: footer,
              ),
          ],
        ),
      ),
    );
  }
}

/// Dark "film" panel with faint scan lines.
class FilmPanel extends StatelessWidget {
  const FilmPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 16,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: CustomPaint(
      painter: _ScanLines(),
      child: Container(
        color: Colors.transparent,
        padding: padding,
        child: child,
      ),
    ),
  );
}

class _ScanLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = C.film);
    final p = Paint()
      ..color = const Color(0x0DCFE6EC)
      ..strokeWidth = 1;
    for (double y = 0; y < size.height; y += 6) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Row(
      children: [
        Expanded(child: Lab(text)),
        ?trailing,
      ],
    ),
  );
}

class Gap extends StatelessWidget {
  const Gap(this.h, {super.key});
  final double h;
  @override
  Widget build(BuildContext context) => SizedBox(height: h);
}

class KeyValueCard extends StatelessWidget {
  const KeyValueCard(this.rows, {super.key});
  final List<(String, String)> rows;
  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Row(
              children: [
                Expanded(
                  child: Text(rows[i].$1, style: txt(15, color: C.dim)),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    rows[i].$2,
                    textAlign: TextAlign.right,
                    style: txt(15, weight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          if (i < rows.length - 1) const Divider(height: 1, color: C.line),
        ],
      ],
    ),
  );
}

class InfoNote extends StatelessWidget {
  const InfoNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, size: 22, color: C.dim),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: txt(14.5, color: C.dim, height: 1.4)),
        ),
      ],
    ),
  );
}

class Disclaimer extends StatelessWidget {
  const Disclaimer({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: txt(13, color: C.dim),
      ),
    ),
  );
}

/// Monospace block on dark background.
class MonoBlock extends StatelessWidget {
  const MonoBlock({super.key, required this.children, this.caption});
  final String? caption;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: C.film,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              caption!,
              style: txt(13, color: C.bone, weight: FontWeight.w600),
            ),
          ),
        ...children,
      ],
    ),
  );
}

/// Highlighted amber byte/token span.
InlineSpan hl(String s, {double size = 12.5}) => WidgetSpan(
  alignment: PlaceholderAlignment.middle,
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 3),
    margin: const EdgeInsets.symmetric(horizontal: 1),
    decoration: BoxDecoration(
      color: C.scan,
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      s,
      style: mono(
        size,
        color: const Color(0xFF1B1304),
        weight: FontWeight.w800,
      ),
    ),
  ),
);

/// Inline code chip used in light text.
InlineSpan codeChip(String s, {double size = 13}) => WidgetSpan(
  alignment: PlaceholderAlignment.middle,
  child: Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: C.soft,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(s, style: mono(size, weight: FontWeight.w700)),
  ),
);

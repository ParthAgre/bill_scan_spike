// The coined. look for the preview screens, from the coined. design system
// (Claude design system "coined.", tokens.json, 17 Nov 2026). coined. itself
// keeps these in lib/constants/coined_tokens.dart and AppTheme; this is a
// stand-in, not a copy. Fonts: coined. uses Inter (text) and Poppins
// (buttons); this test app has neither bundled, so the system font is used.

import 'package:flutter/material.dart';

abstract final class CoinedColors {
  static const cream = Color(0xFFFFF8EC);
  static const pageTop = Color(0xFFFFFCF6);
  static const pageEnd = Color(0xFFF5ECF3);
  static const white = Color(0xFFFFFFFF);
  static const lilacTint = Color(0xFFEFE7F6);
  static const lilac = Color(0xFFD7C8E7);
  static const violet = Color(0xFF756EC3);
  static const coinYellow = Color(0xFFFFDB57);
  static const ink = Color(0xFF2E2945);
  static const inkSoft = Color(0xFF5E5880);
  static const navy = Color(0xFF17235A);
  static const gain = Color(0xFF2FAF7F);
  static const gainSoft = Color(0xFFE2F4EC);
  static const rose = Color(0xFFE07A8C);
  static const roseSoft = Color(0xFFFBE7EB);
  static const line = Color(0xFFE3E0F2);

  // The "needs attention" panel of the Split transactions design.
  static const warnFill = Color(0xFFFFF3CF);
  static const warnBorder = Color(0xFFFFD88B);
  static const warnText = Color(0xFF5C3D00);
}

abstract final class CoinedSpace {
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
}

abstract final class CoinedRadius {
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 28.0;
}

abstract final class CoinedShadow {
  static const card = [
    BoxShadow(color: Color(0x0F2E2945), blurRadius: 20, offset: Offset(0, 6)),
  ];
  static const glow = [
    BoxShadow(color: Color(0x59756EC3), blurRadius: 24, offset: Offset(0, 8)),
  ];
}

abstract final class CoinedText {
  static const screenTitle = TextStyle(
    fontSize: 28,
    height: 34 / 28,
    fontWeight: FontWeight.w700,
    color: CoinedColors.navy,
  );
  static const title = TextStyle(
    fontSize: 24,
    height: 30 / 24,
    fontWeight: FontWeight.w700,
    color: CoinedColors.ink,
  );
  static const subheading = TextStyle(
    fontSize: 15,
    height: 20 / 15,
    fontWeight: FontWeight.w600,
    color: CoinedColors.ink,
  );
  static const body = TextStyle(
    fontSize: 13,
    height: 18 / 13,
    color: CoinedColors.ink,
  );
  static const bodySoft = TextStyle(
    fontSize: 13,
    height: 18 / 13,
    color: CoinedColors.inkSoft,
  );
  static const label = TextStyle(
    fontSize: 11,
    height: 14 / 11,
    fontWeight: FontWeight.w500,
    color: CoinedColors.inkSoft,
  );
  static const caption = TextStyle(
    fontSize: 10,
    height: 13 / 10,
    color: CoinedColors.inkSoft,
  );
  static const switchLabel = TextStyle(
    fontSize: 10,
    height: 13 / 10,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.4,
  );
  static const button = TextStyle(
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w800,
  );
}

/// Pushed screens: the page gradient, the shared header (back chevron, navy
/// title, optional subtitle) and a scrolling body.
class CoinedPage extends StatelessWidget {
  const CoinedPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.bottom,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  /// Pinned under the scrolling body (the primary button).
  final Widget? bottom;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [CoinedColors.pageTop, CoinedColors.pageEnd],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 0),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      icon: const Icon(
                        Icons.chevron_left_rounded,
                        size: 30,
                        color: CoinedColors.ink,
                      ),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    const Spacer(),
                    ?trailing,
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CoinedSpace.s5,
                  0,
                  CoinedSpace.s5,
                  CoinedSpace.s4,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: CoinedText.screenTitle),
                      if (subtitle != null) ...[
                        const SizedBox(height: CoinedSpace.s1),
                        Text(subtitle!, style: CoinedText.bodySoft),
                      ],
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    CoinedSpace.s4,
                    0,
                    CoinedSpace.s4,
                    CoinedSpace.s6,
                  ),
                  children: children,
                ),
              ),
              if (bottom != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    CoinedSpace.s5,
                    CoinedSpace.s2,
                    CoinedSpace.s5,
                    CoinedSpace.s4,
                  ),
                  child: bottom,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A white card: radius 16, soft shadow, 16 padding.
class CoinedCard extends StatelessWidget {
  const CoinedCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(CoinedSpace.s4),
    this.onTap,
    this.color = CoinedColors.white,
    this.border,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color;
  final BoxBorder? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(CoinedRadius.md),
        boxShadow: color == CoinedColors.white ? CoinedShadow.card : null,
        border: border,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(CoinedRadius.md),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// The "needs a look" panel: warm yellow with a reason.
class CoinedNotice extends StatelessWidget {
  const CoinedNotice({super.key, required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: CoinedSpace.s3,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: CoinedColors.warnFill,
        borderRadius: BorderRadius.circular(CoinedRadius.md),
        border: Border.all(color: CoinedColors.warnBorder, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon ?? Icons.warning_amber_rounded,
            size: 18,
            color: CoinedColors.warnText,
          ),
          const SizedBox(width: CoinedSpace.s2),
          Expanded(
            child: Text(
              text,
              style: CoinedText.body.copyWith(
                color: CoinedColors.warnText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 48px pill. Primary: violet with a lavender glow. Secondary: outlined.
class CoinedButton extends StatelessWidget {
  const CoinedButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.primary = true,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = primary ? CoinedColors.white : CoinedColors.ink;
    return Container(
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: primary && enabled ? CoinedShadow.glow : null,
      ),
      child: Material(
        color: primary
            ? (enabled ? CoinedColors.violet : CoinedColors.lilac)
            : Colors.transparent,
        shape: StadiumBorder(
          side: primary
              ? BorderSide.none
              : const BorderSide(color: CoinedColors.lilac, width: 1.5),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(width: CoinedSpace.s2),
                ],
                Text(label, style: CoinedText.button.copyWith(color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The two-way toggle: a lilac track with the chosen side as a white pill.
/// Labels in capitals (owner rule).
class CoinedSegmented extends StatelessWidget {
  const CoinedSegmented({
    super.key,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: CoinedColors.lilacTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                selected: i == selected,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == selected ? CoinedColors.white : null,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: i == selected ? CoinedShadow.card : null,
                    ),
                    child: Text(
                      labels[i].toUpperCase(),
                      style: CoinedText.switchLabel.copyWith(
                        color: i == selected
                            ? CoinedColors.ink
                            : CoinedColors.inkSoft,
                        fontWeight: i == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A labelled input: white, radius 12, a hairline at rest and violet on
/// focus; a yellow border when the parser wasn't sure.
class CoinedField extends StatelessWidget {
  const CoinedField({
    super.key,
    required this.label,
    required this.controller,
    this.unsure,
    this.keyboardType,
    this.onChanged,
    this.prefix,
  });

  final String label;
  final TextEditingController controller;
  final String? unsure;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final String? prefix;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(CoinedRadius.sm),
      borderSide: BorderSide(color: c, width: w),
    );
    final rest = unsure != null ? CoinedColors.warnBorder : CoinedColors.line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: CoinedText.label),
        const SizedBox(height: CoinedSpace.s1 + 2),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          onChanged: onChanged,
          style: CoinedText.subheading,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: unsure != null
                ? CoinedColors.warnFill
                : CoinedColors.white,
            prefixText: prefix,
            prefixStyle: CoinedText.subheading,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: CoinedSpace.s4,
              vertical: 13,
            ),
            enabledBorder: border(rest, unsure != null ? 1.5 : 1),
            focusedBorder: border(CoinedColors.violet, 1.5),
          ),
        ),
        if (unsure != null) ...[
          const SizedBox(height: CoinedSpace.s1),
          Text(
            unsure!,
            style: CoinedText.caption.copyWith(color: CoinedColors.warnText),
          ),
        ],
      ],
    );
  }
}

/// A category: Material rounded icons stand in for coined.'s Lucide icons.
class CoinedCategory {
  const CoinedCategory(this.name, this.icon, this.color);
  final String name;
  final IconData icon;
  final Color color;

  static const all = [
    CoinedCategory('Food', Icons.restaurant_rounded, Color(0xFFFFD88B)),
    CoinedCategory(
      'Groceries',
      Icons.shopping_basket_rounded,
      Color(0xFFBFE3CF),
    ),
    CoinedCategory('Shopping', Icons.shopping_bag_rounded, Color(0xFFD7C8E7)),
    CoinedCategory('Fuel', Icons.local_gas_station_rounded, Color(0xFFADAAD5)),
    CoinedCategory('Health', Icons.medical_services_rounded, Color(0xFFFBD3DA)),
    CoinedCategory('Bills', Icons.receipt_long_rounded, Color(0xFFCFE0FB)),
    CoinedCategory('Other', Icons.sell_rounded, Color(0xFFE9E4DA)),
  ];

  static CoinedCategory of(String name) =>
      all.firstWhere((c) => c.name == name, orElse: () => all.last);
}

/// The round category avatar used in transaction rows and detail.
class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, required this.category, this.size = 40});
  final String category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = CoinedCategory.of(category);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.color, shape: BoxShape.circle),
      child: Icon(c.icon, size: size * 0.48, color: CoinedColors.ink),
    );
  }
}

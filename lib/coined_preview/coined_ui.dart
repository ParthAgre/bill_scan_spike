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

  // Added by the design critique (8 Dec 2026), for text that must pass 4.5:1.
  static const warningSoft = Color(0xFFFFF6DA);
  static const warningText = Color(0xFF6B4E00);
  static const successSoft = Color(0xFFE2F4EC);
  static const successText = Color(0xFF1F7A56);
  static const violetText = Color(0xFF5E4FB0);
  static const roseText = Color(0xFFC24E63);
  static const peach = Color(0xFFEFD2B0);
  static const lilacRing = Color(0xFFA99BD0);
  static const selectedFill = Color(0xFFF7F2FB);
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
  static const nav = [
    BoxShadow(color: Color(0x1A2E2945), blurRadius: 30, offset: Offset(0, 10)),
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

/// Every coined. screen: the page gradient and the header rule from the
/// design (back, title, avatar on every pushed screen), a scrolling body, an
/// optional pinned [bottom] and, on destinations, the nav bar.
class CoinedPage extends StatelessWidget {
  const CoinedPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.bottom,
    this.trailing,
    this.nav,
    this.back = true,
    this.overlay,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  /// Pinned under the scrolling body (the primary button, a summary bar).
  final Widget? bottom;
  final Widget? trailing;

  /// Which nav tab is on, for destinations (Home, a transaction, a person);
  /// null in flows you finish.
  final NavTab? nav;
  final bool back;

  /// Drawn over the body (a toast).
  final Widget? overlay;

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
                padding: EdgeInsets.fromLTRB(back ? 4 : 20, 12, 16, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (back)
                      IconButton(
                        tooltip: 'Back',
                        icon: const Icon(
                          Icons.chevron_left_rounded,
                          size: 30,
                          color: CoinedColors.inkSoft,
                        ),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(top: back ? 4 : 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: CoinedText.screenTitle),
                            if (subtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(subtitle!, style: CoinedText.bodySoft),
                            ],
                          ],
                        ),
                      ),
                    ),
                    ?trailing,
                    const Padding(
                      padding: EdgeInsets.only(top: 4, left: 8),
                      child: ProfileDot(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    ListView(
                      padding: const EdgeInsets.fromLTRB(
                        CoinedSpace.s4,
                        0,
                        CoinedSpace.s4,
                        CoinedSpace.s6,
                      ),
                      children: children,
                    ),
                    ?overlay,
                  ],
                ),
              ),
              ?bottom,
              if (nav != null) CoinedNavBar(active: nav!),
            ],
          ),
        ),
      ),
    );
  }
}

/// The profile avatar at the right of every header (a placeholder here).
class ProfileDot extends StatelessWidget {
  const ProfileDot({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: CoinedColors.lilac, width: 2),
    ),
    child: const Icon(
      Icons.person_outline_rounded,
      size: 20,
      color: CoinedColors.lilacRing,
    ),
  );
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
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final IconData? icon;

  /// A rose fill, for removing or deleting.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = primary || danger
        ? CoinedColors.white
        : (enabled ? CoinedColors.violet : CoinedColors.lilacRing);
    return Container(
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        boxShadow: primary && enabled && !danger ? CoinedShadow.glow : null,
      ),
      child: Material(
        color: danger
            ? CoinedColors.roseText
            : primary
            ? (enabled ? CoinedColors.violet : CoinedColors.lilac)
            : Colors.transparent,
        shape: StadiumBorder(
          side: primary || danger
              ? BorderSide.none
              : BorderSide(
                  color: enabled ? CoinedColors.violet : CoinedColors.lilac,
                  width: 1.5,
                ),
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
    CoinedCategory('Travel', Icons.local_taxi_rounded, Color(0xFFEFE7F6)),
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

/// The nav tabs (coined.'s NavBar: four tabs around the scan button).
enum NavTab { home, transactions, splits, profile }

/// coined.'s bottom nav: a white bar, the active tab's icon on a coin-yellow
/// disc, and the violet scan button in the middle (opens the scanner).
class CoinedNavBar extends StatelessWidget {
  const CoinedNavBar({super.key, required this.active});
  final NavTab active;

  /// Set by the app: what the scan button and the tabs open.
  static void Function(BuildContext)? onScan;
  static void Function(BuildContext, NavTab)? onTab;

  @override
  Widget build(BuildContext context) {
    Widget tab(NavTab t, IconData icon, String label) {
      final on = t == active;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: on ? null : () => onTab?.call(context, t),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? CoinedColors.coinYellow : null,
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: on ? CoinedColors.ink : CoinedColors.inkSoft,
                  ),
                ),
                const SizedBox(height: 2),
                ExcludeSemantics(
                  // One line, shrunk to fit with a large system font size
                  // ("Transactions" wrapped on the owner's phone).
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: CoinedText.label.copyWith(
                        color: on ? CoinedColors.violet : CoinedColors.inkSoft,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: SizedBox(
        height: 106,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              height: 72,
              decoration: BoxDecoration(
                color: CoinedColors.white,
                borderRadius: BorderRadius.circular(CoinedRadius.lg),
                boxShadow: CoinedShadow.nav,
              ),
              child: Row(
                children: [
                  tab(NavTab.home, Icons.home_rounded, 'Home'),
                  tab(
                    NavTab.transactions,
                    Icons.receipt_long_rounded,
                    'Transactions',
                  ),
                  const SizedBox(width: 72),
                  tab(NavTab.splits, Icons.group_rounded, 'Splits'),
                  tab(NavTab.profile, Icons.person_rounded, 'Profile'),
                ],
              ),
            ),
            Positioned(
              top: 0,
              child: Semantics(
                button: true,
                label: 'Scan a QR or a bill',
                child: GestureDetector(
                  onTap: () => onScan?.call(context),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: CoinedColors.violet,
                      border: Border.all(color: CoinedColors.white, width: 4),
                      boxShadow: CoinedShadow.glow,
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: CoinedColors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round initial: people in splits and merchants in lists.
class InitialAvatar extends StatelessWidget {
  const InitialAvatar({
    super.key,
    required this.initial,
    this.bg = CoinedColors.lilacTint,
    this.fg = CoinedColors.ink,
    this.size = 40,
  });

  final String initial;
  final Color bg;
  final Color fg;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
    child: Text(
      initial,
      style: TextStyle(
        fontSize: size * 0.38,
        fontWeight: FontWeight.w700,
        color: fg,
      ),
    ),
  );
}

/// A person's avatar colours: you in violet, friends in turn.
(Color, Color) personColors(String id) {
  if (id == 'me') return (CoinedColors.violet, CoinedColors.white);
  const palette = [
    (CoinedColors.lilacTint, CoinedColors.violetText),
    (CoinedColors.peach, CoinedColors.ink),
    (CoinedColors.successSoft, CoinedColors.successText),
    (CoinedColors.warningSoft, CoinedColors.warningText),
  ];
  // The sample friends in the design's colours (Riya lilac, Kabir peach);
  // anyone else by a hash of the id.
  const fixed = {'riya': 0, 'kabir': 1, 'aditi': 2, 'sameer': 3};
  return palette[fixed[id] ??
      id.codeUnits.fold(0, (s, c) => s + c) % palette.length];
}

/// A radio card: a ring that fills violet when chosen, a title, a line of
/// text and optional extra content.
class CoinedOption extends StatelessWidget {
  const CoinedOption({
    super.key,
    required this.selected,
    required this.title,
    this.text,
    this.trailing,
    this.extra,
    required this.onTap,
  });

  final bool selected;
  final String title;
  final String? text;
  final String? trailing;
  final Widget? extra;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: Material(
        color: selected ? CoinedColors.selectedFill : CoinedColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CoinedRadius.md),
          side: BorderSide(
            color: selected ? CoinedColors.violet : CoinedColors.line,
            width: selected ? 2 : 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(CoinedRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: CoinedColors.white,
                    border: Border.all(
                      color: selected
                          ? CoinedColors.violet
                          : CoinedColors.lilacRing,
                      width: selected ? 6 : 2,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(title, style: CoinedText.subheading),
                          ),
                          if (trailing != null)
                            Text(trailing!, style: CoinedText.subheading),
                        ],
                      ),
                      if (text != null) ...[
                        const SizedBox(height: 2),
                        Text(text!, style: CoinedText.bodySoft),
                      ],
                      ?extra,
                    ],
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

/// A small pill: "Likely match", "Add bill", "Success".
class CoinedPill extends StatelessWidget {
  const CoinedPill(
    this.text, {
    super.key,
    this.bg = CoinedColors.successSoft,
    this.fg = CoinedColors.successText,
    this.icon,
  });

  final String text;
  final Color bg;
  final Color fg;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 11,
            height: 16 / 11,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ],
    ),
  );
}

/// A small capitals heading over a group ("OR ENTER IT YOURSELF").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      text.toUpperCase(),
      style: CoinedText.label.copyWith(letterSpacing: 0.44),
    ),
  );
}

/// The bottom sheet of the design: white, radius 28 at the top, a grab
/// handle, a lilac scrim.
Future<T?> showCoinedSheet<T>(
  BuildContext context,
  Widget Function(BuildContext, StateSetter) builder,
) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  backgroundColor: CoinedColors.white,
  barrierColor: const Color(0x8CD7C8E7),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (c) => StatefulBuilder(
    builder: (c, set) => Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        24 + MediaQuery.of(c).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: CoinedColors.lilac,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            builder(c, set),
          ],
        ),
      ),
    ),
  ),
);

/// The dark toast with an action ("Bill added … · Undo").
class CoinedToast extends StatelessWidget {
  const CoinedToast({
    super.key,
    required this.text,
    this.action,
    this.onAction,
  });

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 48),
    padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
    decoration: BoxDecoration(
      color: CoinedColors.ink,
      borderRadius: BorderRadius.circular(CoinedRadius.md),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: CoinedText.body.copyWith(color: CoinedColors.white),
          ),
        ),
        if (action != null)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: CoinedColors.coinYellow,
              minimumSize: const Size(44, 44),
            ),
            onPressed: onAction,
            child: Text(
              action!,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
      ],
    ),
  );
}

/// "7 Dec 2026, 6:12 PM".
String formatWhen(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '${d.day} ${monthShort(d)} ${d.year}, $h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// "7 Dec".
String formatDay(DateTime d) => '${d.day} ${monthShort(d)}';

String monthShort(DateTime d) => const [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
][d.month - 1];

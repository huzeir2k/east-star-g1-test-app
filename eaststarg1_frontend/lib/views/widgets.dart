import 'package:flutter/material.dart';

import '../theme.dart';

/// Centres content and stops it stretching across wide browser windows.
class CenteredContent extends StatelessWidget {
  final double maxWidth;
  final Widget child;

  const CenteredContent({super.key, this.maxWidth = 680, required this.child});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}

/// A white panel with a thin outline. Tappable when [onTap] is set.
class Panel extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color color;
  final BorderSide border;

  const Panel({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
    this.border = const BorderSide(color: AppColors.line),
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: border,
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A green panel with the inset white outline of a highway guide sign.
class GuideSign extends StatelessWidget {
  final Widget child;

  const GuideSign({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.green,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Container(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.white, width: 3),
          borderRadius: BorderRadius.circular(15),
        ),
        child: child,
      ),
    );
  }
}

/// A yellow diamond, like a warning sign, with a short label inside.
class WarningDiamond extends StatelessWidget {
  final String label;

  const WarningDiamond({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: 0.785398, // 45 degrees
            child: Container(
              width: 39,
              height: 39,
              decoration: BoxDecoration(
                color: AppColors.yellow,
                border: Border.all(color: AppColors.ink, width: 2),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 18,
              height: 1.3,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded progress bar, with an optional tick showing a pass mark.
class ProgressBar extends StatelessWidget {
  final double value;
  final double? marker;
  final double height;
  final Color color;

  const ProgressBar({
    super.key,
    required this.value,
    this.marker,
    this.height = 8,
    this.color = AppColors.green,
  });

  @override
  Widget build(BuildContext context) {
    final marker = this.marker;
    final still = MediaQuery.disableAnimationsOf(context);

    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
            AnimatedContainer(
              duration: Duration(milliseconds: still ? 0 : 250),
              curve: Curves.easeOut,
              width: box.maxWidth * value.clamp(0, 1),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(height),
              ),
            ),
            if (marker != null)
              Positioned(
                left: box.maxWidth * marker - 1.5,
                top: -4,
                bottom: -4,
                child: Container(width: 3, color: AppColors.ink),
              ),
          ],
        ),
      ),
    );
  }
}

/// A road sign picture. The pictures have white backgrounds, so place it on
/// white.
class SignImage extends StatelessWidget {
  final String path;
  final double height;
  final double? width;

  const SignImage({
    super.key,
    required this.path,
    required this.height,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      path,
      height: height,
      width: width,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Road sign',
      errorBuilder: (context, error, stackTrace) => const Icon(
        Icons.image_not_supported,
        size: 48,
        color: AppColors.muted,
      ),
    );
  }
}

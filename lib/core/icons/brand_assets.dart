import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Offline SVG asset registry and `flutter_svg` rendering helper.
abstract final class BrandAssets {
  static const int curatedLogoCount = 64;
  static const String appIconPath = 'assets/branding/app_icon.png';

  /// Returns the asset path for a curated tournament/club logo (`0..63`).
  static String curatedLogoPath(int index) {
    final int safeIndex = index.clamp(0, curatedLogoCount - 1);
    return 'assets/logos/logo_$safeIndex.svg';
  }

  /// Renders a bundled SVG asset with deterministic sizing and semantics.
  static Widget svgAsset(
    String assetPath, {
    double size = 24,
    BoxFit fit = BoxFit.contain,
    ColorFilter? colorFilter,
    String? semanticsLabel,
  }) {
    return SvgPicture.asset(
      assetPath,
      width: size,
      height: size,
      fit: fit,
      colorFilter: colorFilter,
      semanticsLabel: semanticsLabel,
    );
  }
}

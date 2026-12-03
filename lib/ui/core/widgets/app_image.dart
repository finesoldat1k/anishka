import 'package:anishka/config/image_proxy.dart';
import 'package:anishka/ui/core/icons/app_icons.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

class AppImage extends StatelessWidget {
  const AppImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.memCacheWidth,
    this.fallbackLabel,
    this.fallback,
    this.canvasOnly = false,
  });

  final String? url;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final double? width;
  final double? height;
  final Alignment alignment;
  final int? memCacheWidth;
  final String? fallbackLabel;
  final Widget? fallback;

  /// On web, force a canvas-decoded image instead of an HTML `<img>`.
  ///
  /// Use this for images that sit inside a tappable card: an HTML platform
  /// view would otherwise swallow the pointer event. Only use it for hosts
  /// that send CORS headers (for example YouTube thumbnails).
  final bool canvasOnly;

  @override
  Widget build(BuildContext context) {
    final effectiveUrl = _resolveUrl(url);
    final image = effectiveUrl == null || effectiveUrl.isEmpty
        ? fallback ?? _ImageFallback(label: fallbackLabel)
        : kIsWeb
        ? _WebImage(
            url: effectiveUrl,
            fit: fit,
            alignment: alignment,
            width: width,
            height: height,
            fallbackLabel: fallbackLabel,
            fallback: fallback,
          )
        : CachedNetworkImage(
            imageUrl: effectiveUrl,
            fit: fit,
            alignment: alignment,
            width: width,
            height: height,
            memCacheWidth: memCacheWidth,
            fadeInDuration: const Duration(milliseconds: 260),
            fadeOutDuration: const Duration(milliseconds: 120),
            placeholder: (context, url) =>
                fallback ?? const _ImagePlaceholder(),
            errorWidget: (context, url, error) =>
                fallback ?? _ImageFallback(label: fallbackLabel),
          );

    if (borderRadius == null) return image;
    return ClipRRect(borderRadius: borderRadius!, child: image);
  }

  String? _resolveUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    // Apply image proxy for CORS-blocked hosts on web
    if (kIsWeb && ImageProxyConfig.enabled) {
      return ImageProxyConfig.buildProxiedUrl(url);
    }
    return url;
  }
}

class _WebImage extends StatelessWidget {
  const _WebImage({
    required this.url,
    required this.fit,
    required this.alignment,
    this.width,
    this.height,
    this.fallbackLabel,
    this.fallback,
  });

  final String url;
  final BoxFit fit;
  final Alignment alignment;
  final double? width;
  final double? height;
  final String? fallbackLabel;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      alignment: alignment,
      width: width,
      height: height,
      frameBuilder: (context, child, frame, synchronous) =>
          frame != null || synchronous
          ? child
          : fallback ?? const _ImagePlaceholder(),
      // Use canvas strategy since proxy adds CORS headers
      webHtmlElementStrategy: WebHtmlElementStrategy.never,
      errorBuilder: (context, error, stackTrace) =>
          fallback ?? _ImageFallback(label: fallbackLabel),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppColors.surfaceHigh,
            AppColors.surfaceSoft,
            AppColors.surfaceHigh,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: SizedBox.expand(),
    );
  }
}

class _ImageFallback extends StatelessWidget {
  const _ImageFallback({this.label});

  final String? label;

  String? get _initial {
    final value = label?.trim();
    if (value == null || value.isEmpty) return null;
    final match = RegExp(
      r'[a-zа-я0-9]',
      caseSensitive: false,
    ).firstMatch(value);
    return match?.group(0)?.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final initial = _initial;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.surfaceHigh, AppColors.surface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: initial == null
            ? AppIcon(AppIcons.filmSlate, color: AppColors.textFaint, size: 28)
            : Text(
                initial,
                style: TextStyle(
                  fontFamily: 'Unbounded',
                  fontWeight: FontWeight.w700,
                  fontSize: 30,
                  color: AppColors.textFaint,
                ),
              ),
      ),
    );
  }
}

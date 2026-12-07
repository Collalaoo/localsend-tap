import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:routerino/routerino.dart';

/// Shows the soft glow wave used by tap to share.
///
/// Kept intentionally short: it is feedback for a gesture, not a screen.
Future<void> showTapGlow({String? alias}) async {
  final context = Routerino.context;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    return;
  }

  unawaited(HapticFeedback.mediumImpact());
  final entry = OverlayEntry(builder: (_) => _TapGlow(alias: alias));
  overlay.insert(entry);
  await Future<void>.delayed(const Duration(milliseconds: 1100));
  entry.remove();
}

class _TapGlow extends StatelessWidget {
  final String? alias;

  const _TapGlow({this.alias});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: const Duration(milliseconds: 900),
          builder: (context, t, _) {
            final opacity = ((t < 0.6 ? t / 0.6 : (1 - t) / 0.4)).clamp(0.0, 1.0).toDouble();
            return Opacity(
              opacity: opacity,
              child: Transform.translate(
                offset: const Offset(0, -110),
                child: Transform.scale(
                  scale: 0.6 + t * 1.2,
                  child: Container(
                    width: 260,
                    height: 260,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          color.withValues(alpha: 0.55),
                          color.withValues(alpha: 0),
                        ],
                      ),
                    ),
                    child: alias == null
                        ? null
                        : Text(
                            alias!,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: Theme.of(context).colorScheme.onPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

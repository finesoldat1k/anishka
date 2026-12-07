import 'dart:async';

import 'package:anishka/data/storage/app_settings_store.dart';
import 'package:anishka/data/storage/onboarding_store.dart';
import 'package:anishka/data/storage/playback_settings_store.dart';
import 'package:anishka/ui/core/theme/app_colors.dart';
import 'package:anishka/ui/core/theme/app_scroll_behavior.dart';
import 'package:anishka/ui/core/widgets/app_back_button.dart';
import 'package:anishka/ui/core/widgets/holiday_overlay.dart';
import 'package:anishka/ui/core/widgets/preference_card.dart';
import 'package:anishka/ui/onboarding/view_models/onboarding_view_model.dart';
import 'package:anishka/ui/onboarding/widgets/onboarding_footer.dart';
import 'package:anishka/ui/onboarding/widgets/onboarding_header.dart';
import 'package:anishka/ui/onboarding/widgets/onboarding_introduction.dart';
import 'package:anishka/ui/onboarding/widgets/onboarding_navigation.dart';
import 'package:anishka/ui/onboarding/widgets/onboarding_preferences.dart';
import 'package:anishka/ui/onboarding/widgets/onboarding_preview.dart';
import 'package:anishka/ui/onboarding/widgets/onboarding_review.dart';
import 'package:anishka/utils/keyboard.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// A focused setup using the settings page's controls and visual language.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.onboarding,
    required this.canExit,
    this.nextLocation = '/',
  });

  final OnboardingStore? onboarding;
  final bool canExit;
  final String nextLocation;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final OnboardingViewModel _model;
  final _scroll = AppWheelScrollController();
  bool _editingReview = false;

  @override
  void initState() {
    super.initState();
    _model = OnboardingViewModel(
      settings: context.read<AppSettingsStore>(),
      playback: context.read<PlaybackSettingsStore>(),
      onboarding: widget.onboarding,
    );
    FocusManager.instance.addEarlyKeyEventHandler(_handleKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleKey);
    _model.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _goToStep(int step, {bool fromReview = false}) {
    if (_model.saving || step == _model.step) return;
    FocusScope.of(context).unfocus();
    _editingReview = fromReview;
    _model.goToStep(step);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _close() {
    if (!widget.canExit || _model.saving) return;
    _model.discardThemePreview();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/settings');
    }
  }

  Future<void> _finish({bool applyChanges = true}) async {
    if (!await _model.finish(applyChanges: applyChanges) || !mounted) return;
    if (widget.canExit && context.canPop()) {
      context.pop();
    } else {
      context.go(widget.nextLocation);
    }
  }

  void _next() {
    if (_model.saving) return;
    if (_editingReview) {
      _goToStep(OnboardingViewModel.stepCount - 1);
      return;
    }
    if (_model.step == OnboardingViewModel.stepCount - 1) {
      unawaited(_finish());
    } else {
      _goToStep(_model.step + 1);
    }
  }

  KeyEventResult _handleKey(KeyEvent event) {
    if (!mounted ||
        ModalRoute.of(context)?.isCurrent != true ||
        event is KeyUpEvent ||
        hasShortcutModifier ||
        isEditingText ||
        (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.numpadEnter)) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyRepeatEvent) _next();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) => PopScope(
      canPop: !_model.saving && widget.canExit,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _model.discardThemePreview();
        } else if (!_model.saving && !widget.canExit && _model.step > 0) {
          _goToStep(_model.step - 1);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: HolidayOverlay(
          enabled: _model.holidayDecorations,
          child: AppBackScope(
            showBackButton: widget.canExit,
            onBack: _close,
            child: SafeArea(
              bottom: false,
              child: RightEdgeScrollbarScope(
                child: LayoutBuilder(
                  builder: (context, viewport) {
                    final scale =
                        MediaQuery.textScalerOf(context).scale(14) / 14;
                    final wide =
                        viewport.maxWidth >= 1060 * scale &&
                        viewport.maxHeight >= 600;
                    return Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1360),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 28 : 16,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OnboardingHeader(
                                revisiting: widget.canExit,
                                onExit: _model.saving
                                    ? null
                                    : widget.canExit
                                    ? _close
                                    : () => unawaited(
                                        _finish(applyChanges: false),
                                      ),
                              ),
                              if (!wide) ...[
                                OnboardingNavigation(
                                  step: _model.step,
                                  compact: true,
                                  onSelected: _model.saving ? null : _goToStep,
                                ),
                                const SizedBox(height: 4),
                              ],
                              Expanded(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (wide) ...[
                                      SizedBox(
                                        width: 232,
                                        child: NotificationListener<ScrollNotification>(
                                          onNotification: (_) => true,
                                          child:
                                              NotificationListener<
                                                ScrollMetricsNotification
                                              >(
                                                onNotification: (_) => true,
                                                child: ScrollConfiguration(
                                                  behavior:
                                                      ScrollConfiguration.of(
                                                        context,
                                                      ).copyWith(
                                                        scrollbars: false,
                                                      ),
                                                  child: SingleChildScrollView(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 20,
                                                          bottom: 24,
                                                        ),
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .stretch,
                                                      children: [
                                                        OnboardingNavigation(
                                                          step: _model.step,
                                                          onSelected:
                                                              _model.saving
                                                              ? null
                                                              : _goToStep,
                                                        ),
                                                        const SizedBox(
                                                          height: 28,
                                                        ),
                                                        OnboardingPreview(
                                                          model: _model,
                                                        ),
                                                        const SizedBox(
                                                          height: 16,
                                                        ),
                                                        Text(
                                                          'всё можно изменить в настройках',
                                                          textAlign:
                                                              TextAlign.center,
                                                          style:
                                                              preferenceHintStyle,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                        ),
                                      ),
                                      const SizedBox(width: 32),
                                    ],
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Expanded(child: _content(wide: wide)),
                                          OnboardingFooter(
                                            model: _model,
                                            revisiting: widget.canExit,
                                            returnToReview: _editingReview,
                                            onBack: () =>
                                                _goToStep(_model.step - 1),
                                            onNext: _next,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _content({required bool wide}) {
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return SingleChildScrollView(
      key: const ValueKey('welcome-content'),
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(0, wide ? 24 : 22, 0, 28),
      child: AnimatedSwitcher(
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 160),
        layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
        child: Column(
          key: ValueKey('welcome-step-${_model.step}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OnboardingIntroduction(
              step: _model.step,
              revisiting: widget.canExit,
            ),
            const SizedBox(height: 24),
            if (_model.step == OnboardingViewModel.stepCount - 1)
              OnboardingReview(
                model: _model,
                onEdit: (step) => _goToStep(step, fromReview: true),
              )
            else
              OnboardingPreferences(model: _model),
            if (!wide && (_model.step == 1 || _model.step == 3)) ...[
              const SizedBox(height: 20),
              OnboardingPreview(model: _model),
            ],
          ],
        ),
      ),
    );
  }
}

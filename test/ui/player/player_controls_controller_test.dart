import 'package:anishka/ui/player/view_models/player_controls_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hides only when playback state permits it', () async {
    var canHide = false;
    var changes = 0;
    final controller = _controller(
      canHide: () => canHide,
      onChanged: () => changes++,
    );
    addTearDown(controller.dispose);

    controller.reveal();
    await _settle();
    expect(controller.visible, isTrue);
    expect(changes, 0);

    canHide = true;
    controller.reveal();
    await _settle();
    expect(controller.visible, isFalse);
    expect(changes, 1);
  });

  test('menu, keyboard focus, and seek-bar hover prevent auto-hide', () async {
    final controller = _controller(canHide: () => true);
    addTearDown(controller.dispose);

    controller.openMenu();
    await _settle();
    expect(controller.menuOpen, isTrue);
    expect(controller.visible, isTrue);
    controller.closeMenu();
    await _settle();
    expect(controller.menuOpen, isFalse);
    expect(controller.visible, isFalse);

    controller.setFocused(true);
    await _settle();
    expect(controller.visible, isTrue);
    controller.setFocused(false);
    controller.reveal();
    await _settle();
    expect(controller.visible, isFalse);

    controller.setSeekBarHovered(true);
    controller.reveal();
    await _settle();
    expect(controller.visible, isTrue);
    controller.setSeekBarHovered(false);
    await _settle();
    expect(controller.visible, isFalse);
  });

  test(
    'interaction cancels an active timer and starts a new delay on reveal',
    () async {
      final controller = _controller(canHide: () => true);
      addTearDown(controller.dispose);

      controller.reveal();
      controller.setSeekBarHovered(true);
      await _settle();
      expect(controller.visible, isTrue);

      controller.setSeekBarHovered(false);
      await _settle();
      expect(controller.visible, isFalse);

      controller.show();
      await _settle();
      expect(controller.visible, isTrue);
    },
  );

  test('notifies the view when the menu and visibility change', () async {
    var changes = 0;
    final controller = _controller(
      canHide: () => true,
      onChanged: () => changes++,
    );
    addTearDown(controller.dispose);

    controller.openMenu();
    expect(changes, 1);
    controller.closeMenu();
    expect(changes, 2);
    await _settle();
    expect(changes, 3);
  });

  test(
    'disposed controller cancels the timer and ignores later interactions',
    () async {
      var changes = 0;
      final controller = _controller(
        canHide: () => true,
        onChanged: () => changes++,
      );

      controller.reveal();
      controller.dispose();
      controller.reveal();
      await _settle();

      expect(controller.visible, isTrue);
      expect(changes, 0);
    },
  );
}

PlayerControlsController _controller({
  required bool Function() canHide,
  void Function()? onChanged,
}) => PlayerControlsController(
  onChanged: onChanged ?? () {},
  playbackAllowsHide: canHide,
  hideDelay: const Duration(milliseconds: 8),
);

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 16));

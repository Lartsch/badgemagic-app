import 'package:badgemagic/others/converters.dart';
import 'package:badgemagic/others/custom_fx.dart';
import 'package:badgemagic/providers/animation_badge_provider.dart';
import 'package:badgemagic/providers/font_provider.dart';
import 'package:badgemagic/providers/service_locator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

/// Regression for the observed sequence: custom animation with an app
/// font running -> text changed (custom preview updated) -> switched to
/// a STOCK animation -> the text from BEFORE the edit played, until the
/// user pressed the input again.
///
/// Root cause: while a text `[T]` effect is active, handleTextChange
/// must not call badgeAnimation() (it would clear the effect), so the
/// stock pipeline's SOURCE grid went stale — and setAnimationMode()
/// reveals that grid verbatim. [AnimationBadgeProvider.primeNewGrid]
/// keeps it fresh WITHOUT disturbing the running mode.
/// [AnimationBadgeProvider.badgeAnimation] is declared `void async`, so
/// callers cannot await it: yield event-loop turns until [cond] holds.
Future<void> _until(bool Function() cond) async {
  for (int i = 0; i < 100; i++) {
    if (cond()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('condition did not settle');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    if (!GetIt.instance.isRegistered<FontProvider>()) setupLocator();
  });

  test('primeNewGrid refreshes the stock source grid while a custom fx '
      'owns playback', () async {
    final AnimationBadgeProvider provider = AnimationBadgeProvider();
    final AnimationBadgeProvider reference = AnimationBadgeProvider();
    try {
      final List<List<bool>> initial = provider.getNewGrid();
      provider.badgeAnimation('HELLO', Converters(), false);
      await _until(() => provider.getNewGrid() != initial);
      final List<List<bool>> stale = provider.getNewGrid();
      expect(stale, isNotEmpty);

      // The custom effect takes over playback (stock grid untouched).
      provider.playCustomFx(
        id: 'sinescroll',
        generated: GeneratedCustomFx(
          <List<List<bool>>>[
            List<List<bool>>.generate(
                11, (_) => List<bool>.filled(44, false)),
          ],
          <String>[],
        ),
      );
      expect(provider.isCustomFxActive, true);

      // Text edit DURING the custom effect: priming must replace the
      // source grid (pre-fix it stayed 'HELLO' until the next input).
      await provider.primeNewGrid('WORLD', Converters(), false);
      expect(provider.getNewGrid() == stale, false,
          reason: 'mode switch must reveal the EDITED text, not fossil');

      // Semantics: identical to what a plain re-render produces.
      final List<List<bool>> refInitial = reference.getNewGrid();
      reference.badgeAnimation('WORLD', Converters(), false);
      await _until(() => reference.getNewGrid() != refInitial);
      expect(provider.getNewGrid(), equals(reference.getNewGrid()));
    } finally {
      provider.stopAllAnimations();
      reference.stopAllAnimations();
    }
  });

  test('stale-edit races: an older prime must not clobber a newer one',
      () async {
    final AnimationBadgeProvider provider = AnimationBadgeProvider();
    try {
      await provider.primeNewGrid('FIRST', Converters(), false);
      final List<List<bool>> first = provider.getNewGrid();
      await provider.primeNewGrid('SECOND-AND-LONGER', Converters(), false);
      expect(provider.getNewGrid() == first, false);
      await referencelessExpectation(provider, 'FIRST');
    } finally {
      provider.stopAllAnimations();
    }
  });
}

/// Fires an OLDER prime concurrently with a NEWER one; by the time the
/// older finishes, the newer seed is already in flight (nonce pattern =
/// [AnimationBadgeProvider]'s _primeSeq). After both settle, the grid
/// must belong to the NEWER message.
Future<void> referencelessExpectation(
    AnimationBadgeProvider provider, String older) async {
  final Future<void> old = provider.primeNewGrid(older, Converters(), false);
  final Future<void> newer =
      provider.primeNewGrid('THIRDD', Converters(), false);
  await Future.wait([old, newer]);
  final AnimationBadgeProvider straight = AnimationBadgeProvider();
  try {
    final List<List<bool>> straightInitial = straight.getNewGrid();
    straight.badgeAnimation('THIRDD', Converters(), false);
    await _until(() => straight.getNewGrid() != straightInitial);
    expect(provider.getNewGrid(), equals(straight.getNewGrid()));
  } finally {
    straight.stopAllAnimations();
  }
}
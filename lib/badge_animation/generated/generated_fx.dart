/// Registry of all 69 ports of `led_badge.py`'s `fx_*` generators.
///
/// Every generator mirrors its Python source signature:
///
///     def fx_plasma(n_frames, **_): ...      ->  List<List<List<bool>>> fxPlasma({required int nFrames, String? text})
///     def fx_marquee(n_frames, text=..., **_) ->  same, `text` used
///
/// Contract (identical to Python):
///  * returns EXACTLY [nFrames] frames,
///  * each frame is 11 rows x 44 cols of bool, row 0 = top row,
///  * generators are pure (no I/O, no shared mutable state between calls),
///  * text clamping happens at the DISPATCH layer, mirroring
///    `led_badge.py`'s  fn(frames, text=clamp_text_for_effect(name, text))
///    (see `generateFxFrames` in `lib/others/custom_fx.dart`); effects with
///    `text == null` fall back to their Python default text.
///
/// Verification: every generator reproduces the golden spritesheet in
/// `test/fixtures/sprites/<id>.png` (Python-produced, 120 frames, 48 px
/// stride) pixel-for-pixel — see `test/generated_fx_batch_*_test.dart`.
library;

import 'package:badgemagic/badge_animation/generated/fx_boids.dart';
import 'package:badgemagic/badge_animation/generated/fx_boing.dart';
import 'package:badgemagic/badge_animation/generated/fx_beam.dart';
import 'package:badgemagic/badge_animation/generated/fx_life.dart';
import 'package:badgemagic/badge_animation/generated/fx_rocket.dart';
import 'package:badgemagic/badge_animation/generated/fx_ufo.dart';
import 'package:badgemagic/badge_animation/generated/fx_bounce.dart';
import 'package:badgemagic/badge_animation/generated/fx_breakout.dart';
import 'package:badgemagic/badge_animation/generated/fx_cat_mouse.dart';
import 'package:badgemagic/badge_animation/generated/fx_coffee.dart';
import 'package:badgemagic/badge_animation/generated/fx_cylon.dart';
import 'package:badgemagic/badge_animation/generated/fx_diver.dart';
import 'package:badgemagic/badge_animation/generated/fx_dna.dart';
import 'package:badgemagic/badge_animation/generated/fx_drive.dart';
import 'package:badgemagic/badge_animation/generated/fx_equalizer.dart';
import 'package:badgemagic/badge_animation/generated/fx_fire.dart';
import 'package:badgemagic/badge_animation/generated/fx_fireworks.dart';
import 'package:badgemagic/badge_animation/generated/fx_fireworks_portrait.dart';
import 'package:badgemagic/badge_animation/generated/fx_fishing.dart';
import 'package:badgemagic/badge_animation/generated/fx_flythrough.dart';
import 'package:badgemagic/badge_animation/generated/fx_flythrough2.dart';
import 'package:badgemagic/badge_animation/generated/fx_glitch.dart';
import 'package:badgemagic/badge_animation/generated/fx_gum.dart';
import 'package:badgemagic/badge_animation/generated/fx_heart_balloons.dart';
import 'package:badgemagic/badge_animation/generated/fx_heartbeat.dart';
import 'package:badgemagic/badge_animation/generated/fx_invaders.dart';
import 'package:badgemagic/badge_animation/generated/fx_jelly.dart';
import 'package:badgemagic/badge_animation/generated/fx_lissajous.dart';
import 'package:badgemagic/badge_animation/generated/fx_live.dart';
import 'package:badgemagic/badge_animation/generated/fx_marquee.dart';
import 'package:badgemagic/badge_animation/generated/fx_matrix.dart';
import 'package:badgemagic/badge_animation/generated/fx_metaballs.dart';
import 'package:badgemagic/badge_animation/generated/fx_moody.dart';
import 'package:badgemagic/badge_animation/generated/fx_moon.dart';
import 'package:badgemagic/badge_animation/generated/fx_newton.dart';
import 'package:badgemagic/badge_animation/generated/fx_nyan_cat.dart';
import 'package:badgemagic/badge_animation/generated/fx_oscilloscope.dart';
import 'package:badgemagic/badge_animation/generated/fx_pacman.dart';
import 'package:badgemagic/badge_animation/generated/fx_palm.dart';
import 'package:badgemagic/badge_animation/generated/fx_peekaboo.dart';
import 'package:badgemagic/badge_animation/generated/fx_periscope.dart';
import 'package:badgemagic/badge_animation/generated/fx_plasma.dart';
import 'package:badgemagic/badge_animation/generated/fx_pong.dart';
import 'package:badgemagic/badge_animation/generated/fx_pulse.dart';
import 'package:badgemagic/badge_animation/generated/fx_pulse2.dart';
import 'package:badgemagic/badge_animation/generated/fx_pulse_portrait.dart';
import 'package:badgemagic/badge_animation/generated/fx_radar.dart';
import 'package:badgemagic/badge_animation/generated/fx_rain.dart';
import 'package:badgemagic/badge_animation/generated/fx_raindrops.dart';
import 'package:badgemagic/badge_animation/generated/fx_rasterbars.dart';
import 'package:badgemagic/badge_animation/generated/fx_raypulse.dart';
import 'package:badgemagic/badge_animation/generated/fx_satellite.dart';
import 'package:badgemagic/badge_animation/generated/fx_signal.dart';
import 'package:badgemagic/badge_animation/generated/fx_sinescroll.dart';
import 'package:badgemagic/badge_animation/generated/fx_snake.dart';
import 'package:badgemagic/badge_animation/generated/fx_sparkle.dart';
import 'package:badgemagic/badge_animation/generated/fx_splat.dart';
import 'package:badgemagic/badge_animation/generated/fx_splitflap.dart';
import 'package:badgemagic/badge_animation/generated/fx_starfield.dart';
import 'package:badgemagic/badge_animation/generated/fx_starfield2.dart';
import 'package:badgemagic/badge_animation/generated/fx_subwoofer.dart';
import 'package:badgemagic/badge_animation/generated/fx_tank.dart';
import 'package:badgemagic/badge_animation/generated/fx_tunnel.dart';
import 'package:badgemagic/badge_animation/generated/fx_twister.dart';
import 'package:badgemagic/badge_animation/generated/fx_typewriter.dart';
import 'package:badgemagic/badge_animation/generated/fx_warp.dart';
import 'package:badgemagic/badge_animation/generated/fx_wave.dart';
import 'package:badgemagic/badge_animation/generated/fx_wavecurl.dart';
import 'package:badgemagic/badge_animation/generated/fx_wipers.dart';

typedef FxGenerator = List<List<List<bool>>> Function({
  required int nFrames,
  String? text,
});

/// Python's default frame budget (`led_badge.py` previews/goldens use 120;
/// hardware budget is 123 frames — `customFxMaxFrames`).
const int defaultFxFrameCount = 120;

/// id -> generator, in `led_badge.py`'s EFFECTS order.


final Map<String, FxGenerator> generatedFxRegistry = <String, FxGenerator>{
  'plasma': fxPlasma,
  'fire': fxFire,
  'matrix': fxMatrix,
  'starfield': fxStarfield,
  'starfield2': fxStarfield2,
  'warp': fxWarp,
  'tunnel': fxTunnel,
  'raypulse': fxRaypulse,
  'flythrough': fxFlythrough,
  'flythrough2': fxFlythrough2,
  'twister': fxTwister,
  'dna': fxDna,
  'wave': fxWave,
  'wavecurl': fxWavecurl,
  'oscilloscope': fxOscilloscope,
  'heartbeat': fxHeartbeat,
  'pulse': fxPulse,
  'pulse2': fxPulse2,
  'pulse-portrait': fxPulsePortrait,
  'heart-balloons': fxHeartBalloons,
  'lissajous': fxLissajous,
  'metaballs': fxMetaballs,
  'cylon': fxCylon,
  'rasterbars': fxRasterbars,
  'equalizer': fxEqualizer,
  'subwoofer': fxSubwoofer,
  'radar': fxRadar,
  'signal': fxSignal,
  'newton': fxNewton,
  'raindrops': fxRaindrops,
  'rain': fxRain,
  'fireworks': fxFireworks,
  'nyan-cat': fxNyanCat,
  'pacman': fxPacman,
  'breakout': fxBreakout,
  'pong': fxPong,
  'snake': fxSnake,
  'invaders': fxInvaders,
  'life': fxLife,
  'boids': fxBoids,
  'gum': fxGum,
  'boing': fxBoing,
  'splat': fxSplat,
  'moody': fxMoody,
  'coffee': fxCoffee,
  'palm': fxPalm,
  'rocket': fxRocket,
  'fireworks-portrait': fxFireworksPortrait,
  'satellite': fxSatellite,
  'beam': fxBeam,
  'diver': fxDiver,
  'periscope': fxPeriscope,
  'fishing': fxFishing,
  'drive': fxDrive,
  'ufo': fxUfo,
  'jelly': fxJelly,
  'cat-mouse': fxCatMouse,
  'tank': fxTank,
  'moon': fxMoon,
  'sinescroll': fxSinescroll,
  'marquee': fxMarquee,
  'typewriter': fxTypewriter,
  'bounce': fxBounce,
  'splitflap': fxSplitflap,
  'sparkle': fxSparkle,
  'glitch': fxGlitch,
  'peekaboo': fxPeekaboo,
  'wipers': fxWipers,
  'live': fxLive,
};

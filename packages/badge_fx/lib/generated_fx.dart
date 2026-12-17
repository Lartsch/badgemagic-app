/// Registry of all 68 effect's `fx_*` generators.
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
///    historical call shape: fn(frames, text=clamp_text_for_effect(name, text))
///    (see `generateFxFrames` in `lib/others/custom_fx.dart`); effects with
///    `text == null` fall back to their Python default text.
///
/// Verification: every generator reproduces the golden spritesheet in
/// `test/fixtures/sprites/<id>.png` (Python-produced, 120 frames, 48 px
/// stride) pixel-for-pixel — see `test/generated_fx_batch_*_test.dart`.
library;

import 'fx_boids.dart';
import 'fx_boing.dart';
import 'fx_beam.dart';
import 'fx_life.dart';
import 'fx_rocket.dart';
import 'fx_ufo.dart';
import 'fx_bounce.dart';
import 'fx_breakout.dart';
import 'fx_cat_mouse.dart';
import 'fx_coffee.dart';
import 'fx_creeper.dart';
import 'fx_cylon.dart';
import 'fx_diver.dart';
import 'fx_dna.dart';
import 'fx_drive.dart';
import 'fx_equalizer.dart';
import 'fx_fire.dart';
import 'fx_fireworks.dart';
import 'fx_fireworks_portrait.dart';
import 'fx_fishing.dart';
import 'fx_flythrough.dart';
import 'fx_glitch.dart';
import 'fx_gum.dart';
import 'fx_heart_balloons.dart';
import 'fx_heartbeat.dart';
import 'fx_invaders.dart';
import 'fx_jelly.dart';
import 'fx_joint.dart';
import 'fx_lavalamp.dart';
import 'fx_lissajous.dart';
import 'fx_live.dart';
import 'fx_marquee.dart';
import 'fx_matrix.dart';
import 'fx_metaballs.dart';
import 'fx_moody.dart';
import 'fx_moon.dart';
import 'fx_newton.dart';
import 'fx_newton_big.dart';
import 'fx_nyan_cat.dart';
import 'fx_oscilloscope.dart';
import 'fx_pacman.dart';
import 'fx_palm.dart';
import 'fx_peekaboo.dart';
import 'fx_periscope.dart';
import 'fx_plasma.dart';
import 'fx_pong.dart';
import 'fx_pulse.dart';
import 'fx_pulse2.dart';
import 'fx_pulse_portrait.dart';
import 'fx_radar.dart';
import 'fx_rain.dart';
import 'fx_raindrops.dart';
import 'fx_rasterbars.dart';
import 'fx_raypulse.dart';
import 'fx_satellite.dart';
import 'fx_signal.dart';
import 'fx_sinescroll.dart';
import 'fx_snake.dart';
import 'fx_sparkle.dart';
import 'fx_splat.dart';
import 'fx_splitflap.dart';
import 'fx_starfield.dart';
import 'fx_starfield2.dart';
import 'fx_subwoofer.dart';
import 'fx_tank.dart';
import 'fx_tnt.dart';
import 'fx_tunnel.dart';
import 'fx_twister.dart';
import 'fx_typewriter.dart';
import 'fx_warp.dart';
import 'fx_wave.dart';
import 'fx_wavecurl.dart';
import 'fx_wipers.dart';

typedef FxGenerator = List<List<List<bool>>> Function({
  required int nFrames,
  String? text,
});

/// Historical default frame budget (previews/goldens use 120;
/// hardware budget is 123 frames — `customFxMaxFrames`).
const int defaultFxFrameCount = 120;

/// id -> generator.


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
  'tnt': fxTnt,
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
  'newton-big': fxNewtonBig,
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
  'creeper': fxCreeper,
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
  'joint': fxJoint,
  'lavalamp': fxLavalamp,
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

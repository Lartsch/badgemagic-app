// Effect catalog. Hand-maintained - THE APP IS THE SOURCE OF TRUTH.
// (It used to be generated from a Python registry; that pipeline is gone.)
//
// After changing a generator, pin its new frames with:
//   dart run tools/led_badge_cli/bin/fx_review.dart bless <effect-id>

/// One custom animation from the local `generatedFxRegistry`
/// (generated procedurally at runtime - no bundled assets).
class CustomFx {
  final String id;
  final String name;
  final int defaultSpeed;
  final bool portrait;
  final String category;
  final bool text;
  final String description;

  const CustomFx({
    required this.id,
    required this.name,
    required this.defaultSpeed,
    required this.portrait,
    required this.category,
    required this.text,
    required this.description,
  });
}

/// All custom animations, in registry order (grouped by category).
const List<CustomFx> customFxList = [
  CustomFx(id: 'plasma', name: 'Plasma', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Multi-sine interference plasma'),
  CustomFx(id: 'fire', name: 'Fire', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Licking flame tongues with rising ember sparks'),
  CustomFx(id: 'matrix', name: 'Matrix', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Periodic digital rain with shimmering trails'),
  CustomFx(id: 'starfield', name: 'Starfield', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Center-emergence starfield: non-touching runs radiating from one pixel, 1px wide growing to 2px at the rim'),
  CustomFx(id: 'starfield2', name: 'Starfield 2', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'ALT starfield: center-origin polar rays off one emitter pixel, ramped depth speed'),
  CustomFx(id: 'warp', name: 'Warp', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Hyperspace vector speed-lines from vanishing point'),
  CustomFx(id: 'tunnel', name: 'Tunnel', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: '90s demoscene XOR checkerboard wormhole'),
  CustomFx(id: 'raypulse', name: 'Raypulse', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Warp dashes streaming outward along 8 converging rays'),
  CustomFx(id: 'flythrough', name: 'Flythrough', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'gate-seated tunnel: hairline depth rings marching out of a portal'),
  CustomFx(id: 'joint', name: 'Joint', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Full-height face takes a hit off a half-screen joint, pockets it under the screen, exhales a big cloud right, brings the joint back'),
  CustomFx(id: 'tnt', name: 'TNT', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Landscape: a lever snaps, a redstone line runs the signal into an TNT block, the block white-flashes and blows, debris falls, block rebuilds'),
  CustomFx(id: 'twister', name: 'Twister', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Amiga 3D horizontal rotating twister bar'),
  CustomFx(id: 'dna', name: 'DNA', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: '3D rotating double helix with base rungs'),
  CustomFx(id: 'wave', name: 'Wave', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Rolling surf: early-rising swells that roll out and break into fizz'),
  CustomFx(id: 'wavecurl', name: 'Wavecurl', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Breaking swell rises, curls and splashes a static shoreline'),
  CustomFx(id: 'oscilloscope', name: 'Oscilloscope', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'AM/FM synthesizer waveform with harmonic overtones'),
  CustomFx(id: 'heartbeat', name: 'Heartbeat', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Hospital ICU ECG cardiac monitor with pulsing heart'),
  CustomFx(id: 'pulse', name: 'Pulse', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Pulsating centered heart sending ripples to all four edges'),
  CustomFx(id: 'pulse2', name: 'Pulse 2', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'TEMP pulse variant: same ripple physics, improved heart seed'),
  CustomFx(id: 'lissajous', name: 'Lissajous', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Parametric Lissajous knot with phosphor trail'),
  CustomFx(id: 'metaballs', name: 'Metaballs', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Liquid organic merging metaball blobs'),
  CustomFx(id: 'cylon', name: 'Cylon', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Battlestar / K.I.T.T. sweeping scanner eye'),
  CustomFx(id: 'rasterbars', name: 'Rasterbars', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'C64/Amiga overlapping copper raster bars'),
  CustomFx(id: 'equalizer', name: 'Equalizer', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: '22-band spectrum meter with song-style beat ballistics'),
  CustomFx(id: 'subwoofer', name: 'Subwoofer', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Dense dot mosaic pulsing in dots only: every kick bursts a 1px-gap wave outward from the centre'),
  CustomFx(id: 'radar', name: 'Radar', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Rotating sonar sweep illuminating target blips'),
  CustomFx(id: 'signal', name: 'Signal', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Slim radio tower transmitting expanding wave arcs'),
  CustomFx(id: 'newton', name: 'Newton', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: '5-ball Newton\'s Cradle pendulum physics'),
  CustomFx(id: 'newton-big', name: 'Newton Big', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Frameless cradle: five packed 4x4 nub balls on bare ropes, corners free so every contact stays separated'),
  CustomFx(id: 'raindrops', name: 'Raindrops', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Sparse, gentle concentric water ripples'),
  CustomFx(id: 'rain', name: 'Rain', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Side-view storm: ordered 1px drop curtains, drifting clouds, splash sparkles, lightning'),
  CustomFx(id: 'fireworks', name: 'Fireworks', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Staggered rocket launches & radial starbursts'),
  CustomFx(id: 'nyan-cat', name: 'Nyan Cat', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Nyan cat: 13-frame embedded pixel-art loop, bobbing cat on a wiggling trail'),
  CustomFx(id: 'pacman', name: 'Pacman', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Arcade Pac-Man: dot run, corner power pellet, frightened ghost -> 200 score, eyes fly home, next round forms'),
  CustomFx(id: 'breakout', name: 'Breakout', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Autonomous Atari Breakout with brick destruction'),
  CustomFx(id: 'pong', name: 'Pong', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Autonomous retro Pong rally with AI paddles'),
  CustomFx(id: 'snake', name: 'Snake', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Self-playing AI Snake hunting food pellets'),
  CustomFx(id: 'invaders', name: 'Invaders', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Space Invaders formation & bottom laser defense'),
  CustomFx(id: 'life', name: 'Life', defaultSpeed: 6, portrait: false, category: 'Landscape', text: false, description: 'Conway\'s Game of Life with glider injection'),
  CustomFx(id: 'boids', name: 'Boids', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Toroidal flocking boids with motion trails'),
  CustomFx(id: 'gum', name: 'Gum', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'A face blows a gum bubble until it bursts'),
  CustomFx(id: 'boing', name: 'Boing', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Slapstick squash-and-stretch ball slamming side to side'),
  CustomFx(id: 'splat', name: 'Splat', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'A fly rattles the wall, SPLAT, then its legs wiggle'),
  CustomFx(id: 'moody', name: 'Moody', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Cartoon face cycling smiles, frowns, surprise and goof'),
  CustomFx(id: 'coffee', name: 'Coffee', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Coffee break: googly mug steams, caffeinated vibration, contented sip'),
  CustomFx(id: 'drive', name: 'Drive', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Night drive: a car cruises rolling hills past swaying street lamps'),
  CustomFx(id: 'ufo', name: 'UFO', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'A saucer slides in, beams up a cow and exits stage right'),
  CustomFx(id: 'jelly', name: 'Jelly', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Jellyfish drifting on a current, wrapping both panel edges'),
  CustomFx(id: 'cat-mouse', name: 'Cat Mouse', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Cartoon gag: a cat bolts after a mouse and trots back to nap'),
  CustomFx(id: 'tank', name: 'Tank', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Tank hunts a man on a one-row floor: duck, hit, rise, two shells'),
  CustomFx(id: 'moon', name: 'Moon', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Moonrise over a one-row floor; a wolf howls while the moon is high'),
  CustomFx(id: 'peekaboo', name: 'Peekaboo', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Cute robot peeks in from all four edges and says hi'),
  CustomFx(id: 'wipers', name: 'Wipers', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'Windshield wipers sweep arcs across rain-dotted glass'),
  CustomFx(id: 'live', name: 'Live', defaultSpeed: 8, portrait: false, category: 'Landscape', text: false, description: 'REC: blinking recording dot on the left, static LIVE banner'),
  CustomFx(id: 'creeper', name: 'Creeper', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: a Minecraft creeper steps in place, hisses (white flicker), detonates full-frame, rains ashparks and rebuilds top-down'),
  CustomFx(id: 'pulse-portrait', name: 'Pulse Portrait', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait pulse: heart-balloons\' heart low on the strip, pulse\'s ripples climbing to the top'),
  CustomFx(id: 'heart-balloons', name: 'Heart Balloons', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: a big 3-stage heartbeat releases static heart balloons upward'),
  CustomFx(id: 'palm', name: 'Palm', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Sun over a swaying palm; bird crossing, a coconut dropping, still sand'),
  CustomFx(id: 'rocket', name: 'Rocket', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait liftoff: a ship ignites on the pad and climbs out of frame'),
  CustomFx(id: 'fireworks-portrait', name: 'Fireworks Portrait', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: rockets climb a tall night sky and bloom over a skyline'),
  CustomFx(id: 'satellite', name: 'Satellite', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: a satellite glides down the sky past a swirl of shooting stars'),
  CustomFx(id: 'beam', name: 'Beam', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: a hovering saucer beams up a stick figure and pockets it'),
  CustomFx(id: 'diver', name: 'Diver', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: a diver holds depth; bubbles race to the surface'),
  CustomFx(id: 'lavalamp', name: 'Lava Lamp', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: display IS the lamp — breathing wax pools flush to both ends, four multi-speed blobs that sway, squash into the ceiling, fuse or bounce back midway'),
  CustomFx(id: 'periscope', name: 'Periscope', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: a submarine scope rises, scans and retracts'),
  CustomFx(id: 'fishing', name: 'Fishing', defaultSpeed: 8, portrait: true, category: 'Portrait', text: false, description: 'Portrait: the line drops, a fish nibbles exactly once, then leaves'),
  CustomFx(id: 'sinescroll', name: 'Sinescroll', defaultSpeed: 8, portrait: false, category: 'Text effects', text: true, description: 'Amiga sine-wave scrolling text + emoji banner'),
  CustomFx(id: 'marquee', name: 'Marquee', defaultSpeed: 8, portrait: false, category: 'Text effects', text: true, description: 'Smooth LED ticker with animated chase borders'),
  CustomFx(id: 'typewriter', name: 'Typewriter', defaultSpeed: 8, portrait: false, category: 'Text effects', text: true, description: 'Terminal typewriter with blinking block cursor'),
  CustomFx(id: 'bounce', name: 'Bounce', defaultSpeed: 8, portrait: false, category: 'Text effects', text: true, description: 'DVD-screensaver bouncing text/emoji logo'),
  CustomFx(id: 'splitflap', name: 'Splitflap', defaultSpeed: 8, portrait: false, category: 'Text effects', text: true, description: 'Airport split-flap / password-cracker glyph lock'),
  CustomFx(id: 'sparkle', name: 'Sparkle', defaultSpeed: 8, portrait: false, category: 'Text effects', text: true, description: 'Centered banner surrounded by twinkling stars'),
  CustomFx(id: 'glitch', name: 'Glitch', defaultSpeed: 8, portrait: false, category: 'Text effects', text: true, description: 'Cyberpunk static burst & scanline tear reveal'),
];

/// Lookup a custom animation by its stable id.
CustomFx? customFxById(String id) {
  for (final fx in customFxList) {
    if (fx.id == id) return fx;
  }
  return null;
}


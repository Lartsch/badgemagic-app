import 'dart:io';

import 'package:badgemagic/badge_animation/generated/np_random.dart';
import 'package:flutter_test/flutter_test.dart';

/// Validates [Pcg64] and [NpRandomState] against reference sequences dumped
/// from numpy 2.5.5 itself (`test/fixtures/numpy_rng_vectors.txt`).
void main() {
  final String raw =
      File('test/fixtures/numpy_rng_vectors.txt').readAsStringSync();

  final List<({int seed, List<String> raws, String state, String inc})>
      pcgSeeds = [];
  final List<({int seed, List<double> vals})> pcgDoubles = [];
  final List<({int seed, List<int> words})> mtWords = [];
  final List<({int seed, List<double> vals})> mtSamples = [];
  List<int> ints8 = [], ints41 = [];
  List<String> interleave = <String>[];

  for (final String line in raw.split('\n')) {
    RegExpMatch? m;
    if ((m = RegExp(r'^pcg64 seed=(\d+) state=(\d+) inc=(\d+)').firstMatch(
            line)) !=
        null) {
      pcgSeeds.add((
        seed: int.parse(m!.group(1)!),
        state: m.group(2)!,
        inc: m.group(3)!,
        raws: <String>[],
      ));
    } else if ((m =
            RegExp(r'^\s+pcg64_first256_u64=([0-9a-f,]+)').firstMatch(line)) !=
        null) {
      pcgSeeds.last = (
        seed: pcgSeeds.last.seed,
        state: pcgSeeds.last.state,
        inc: pcgSeeds.last.inc,
        raws: m!
            .group(1)!
            .split(',')
            .map((s) => s.padLeft(16, '0'))
            .toList(),
      );
    } else if ((m = RegExp(r'^pcg64_doubles seed=(\d+)=(.+)$').firstMatch(line)) !=
        null) {
      pcgDoubles.add((
        seed: int.parse(m!.group(1)!),
        vals: m.group(2)!.split(',').map(double.parse).toList(),
      ));
    } else if ((m = RegExp(r'^npsmt seed=(\d+)=([0-9a-f,]+)$').firstMatch(line)) !=
        null) {
      mtWords.add((
        seed: int.parse(m!.group(1)!),
        words: m.group(2)!.split(',').map((s) => int.parse(s, radix: 16)).toList(),
      ));
    } else if ((m =
            RegExp(r'^npsmt_sample seed=(\d+)=(.+)$').firstMatch(line)) != null) {
      mtSamples.add((
        seed: int.parse(m!.group(1)!),
        vals: m.group(2)!.split(',').map(double.parse).toList(),
      ));
    } else if (line.startsWith('ints1337_0_8=')) {
      ints8 = line.substring(13).split(',').map(int.parse).toList();
    } else if (line.startsWith('ints1337_0_41=')) {
      ints41 = line.substring(14).split(',').map(int.parse).toList();
    } else if (line.startsWith('interleave=')) {
      interleave = line.substring(11).split(',');
    }
  }

  String hex64(int v) =>
      (v >>> 32).toRadixString(16).padLeft(8, '0') +
      (v & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');

  group('Pcg64 == numpy default_rng', () {
    for (final s in pcgSeeds) {
      test('seed ${s.seed}: ${s.raws.length} raw u64 outputs', () {
        if (s.raws.isEmpty) return;
        final Pcg64 g = Pcg64.fromParts(s.state, s.inc);
        for (int i = 0; i < s.raws.length; i++) {
          expect(hex64(g.raw()), s.raws[i],
              reason: 'raw #$i diverged (seed ${s.seed})');
        }
      });
    }

    for (final d in pcgDoubles) {
      test('seed ${d.seed}: Generator.random() doubles', () {
        final Pcg64 g = Pcg64.forSeed(d.seed);
        for (int i = 0; i < d.vals.length; i++) {
          expect(g.random(), d.vals[i], reason: 'random() #$i');
        }
      });
    }

    test('seed 1337: integers(0,8) — multiply-high bounded fill', () {
      final Pcg64 g = Pcg64.forSeed(1337);
      for (int i = 0; i < ints8.length; i++) {
        expect(g.integers(0, 8), ints8[i], reason: 'draw #$i');
      }
    });

    test('seed 1337: integers(0,41) — with rejection path', () {
      final Pcg64 g = Pcg64.forSeed(1337);
      for (int i = 0; i < ints41.length; i++) {
        expect(g.integers(0, 41), ints41[i], reason: 'draw #$i');
      }
    });

    test('seed 1337: interleaved integers(0,41) + random()', () {
      final Pcg64 g = Pcg64.forSeed(1337);
      for (int i = 0; i < interleave.length; i++) {
        if (i.isEven) {
          expect(g.integers(0, 41).toString(), interleave[i],
              reason: 'interleave int #$i');
        } else {
          expect(g.random(), double.parse(interleave[i]),
              reason: 'interleave random() #$i');
        }
      }
    });
  });

  group('NpRandomState == numpy legacy RandomState', () {
    for (final w in mtWords) {
      test('seed ${w.seed}: MT19937 words', () {
        final NpRandomState rs = NpRandomState(w.seed);
        for (int i = 0; i < w.words.length; i++) {
          expect(hex64(rs.genrandUint32()), hex64(w.words[i]),
              reason: 'word #$i');
        }
      });
    }
    for (final s in mtSamples) {
      test('seed ${s.seed}: random_sample()', () {
        final NpRandomState rs = NpRandomState(s.seed);
        for (int i = 0; i < s.vals.length; i++) {
          expect(rs.randomSample(), s.vals[i], reason: 'sample #$i');
        }
      });
    }
  });
}
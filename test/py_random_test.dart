import 'dart:io';

import 'package:badgemagic/badge_animation/generated/py_random.dart';
import 'package:flutter_test/flutter_test.dart';

/// Validates [PyRandom] against reference sequences dumped from the real
/// CPython interpreter (`test/fixtures/py_random_vectors.txt`).
///
/// Each seed block contains fresh-per-stream patterns, mirroring how the
/// vectors were generated (a new `random.Random(seed)` per stream kind).
void main() {
  final String raw =
      File('test/fixtures/py_random_vectors.txt').readAsStringSync();
  final List<Map<String, List<String>>> seeds = [];
  Map<String, List<String>>? current;
  for (final String line in raw.split('\n')) {
    if (line.startsWith('#') || line.trim().isEmpty) continue;
    if (line.startsWith('seed=')) {
      current = <String, List<String>>{
        'seed': <String>[line.substring(5)],
      };
      seeds.add(current);
      continue;
    }
    final int eq = line.indexOf('=');
    current![line.substring(0, eq)] = line.substring(eq + 1).split(',');
  }
  if (seeds.length != 9) {
    throw StateError('expected 9 seed blocks, parsed ${seeds.length}');
  }

  group('PyRandom == CPython random.Random', () {
    for (final Map<String, List<String>> block in seeds) {
      final int seed = int.parse(block['seed']!.single);
      final List<double> randoms =
          block['random']!.map(double.parse).toList();
      final List<int> i063 = block['randint0_63']!.map(int.parse).toList();
      final List<int> i05 = block['randint0_5']!.map(int.parse).toList();
      final List<int> i043 = block['randint0_43']!.map(int.parse).toList();
      final List<int> choice = block['choice']!.map(int.parse).toList();
      final List<double> uniform =
          block['uniform']!.map(double.parse).toList();
      final List<int> shuffle44 =
          block['shuffle44']!.map(int.parse).toList();
      final List<String> mixed = block['mixed']!;

      test('seed $seed: random()', () {
        final PyRandom r = PyRandom(seed);
        for (int i = 0; i < randoms.length; i++) {
          expect(r.random(), randoms[i],
              reason: 'random() draw $i diverged');
        }
      });

      test('seed $seed: randint(0,63)/(0,5)/(0,43)', () {
        final PyRandom a = PyRandom(seed);
        final PyRandom b = PyRandom(seed);
        final PyRandom c = PyRandom(seed);
        for (int i = 0; i < i063.length; i++) {
          expect(a.randint(0, 63), i063[i], reason: 'randint(0,63) #$i');
        }
        for (int i = 0; i < i05.length; i++) {
          expect(b.randint(0, 5), i05[i], reason: 'randint(0,5) #$i');
        }
        for (int i = 0; i < i043.length; i++) {
          expect(c.randint(0, 43), i043[i], reason: 'randint(0,43) #$i');
        }
      });

      test('seed $seed: choice + uniform', () {
        final PyRandom a = PyRandom(seed);
        final PyRandom b = PyRandom(seed);
        for (int i = 0; i < choice.length; i++) {
          expect(a.choice([2, 3, 4]), choice[i], reason: 'choice #$i');
        }
        for (int i = 0; i < uniform.length; i++) {
          expect(b.uniform(0, 6.283185307179586), uniform[i],
              reason: 'uniform #$i');
        }
      });

      test('seed $seed: shuffle(0..43) + mixed stream', () {
        final PyRandom a = PyRandom(seed);
        final List<int> x = List<int>.generate(44, (i) => i);
        a.shuffle(x);
        expect(x, shuffle44, reason: 'shuffle order');

        final PyRandom m = PyRandom(seed);
        int idx = 0;
        for (int i = 0; i < 10; i++) {
          expect(m.randint(0, 43).toString(), mixed[idx++]);
          expect(m.randint(0, 10).toString(), mixed[idx++]);
          expect(m.random().toString(), mixed[idx++]);
        }
      });
    }
  });
}
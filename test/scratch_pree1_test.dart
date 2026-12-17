import 'package:badgemagic/others/converters.dart';
import 'package:badgemagic/providers/font_provider.dart';
import 'package:badgemagic/providers/service_locator.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    if (!GetIt.instance.isRegistered<FontProvider>()) setupLocator();
  });

  test('capture pre-E1 goldens + manifest order', () async {
    // ignore: avoid_print
    print('--- GOLDENS ---');
    final Converters c = Converters();
    for (final String probe
        in <String>['AB<<1000>>', 'AB<<1019>>', 'X<<1007>>']) {
      final List<String> out = await c.messageTohex(probe, false);
      // ignore: avoid_print
      print('$probe -> $out');
    }

    final AssetManifest manifest =
        await AssetManifest.loadFromAssetBundle(rootBundle);
    final List<String> vec = manifest
        .listAssets()
        .where((String k) => k.startsWith('assets/vectors/'))
        .toList();
    final List<String> sorted = List<String>.of(vec)..sort();
    // ignore: avoid_print
    print('--- VECTORS total=${vec.length} '
        'manifest==sorted:${vec.join() == sorted.join()}');
    // ignore: avoid_print
    print('first4: ${vec.sublist(0, 4)}');
    // ignore: avoid_print
    print('last4: ${vec.sublist(vec.length - 4)}');
  });
}
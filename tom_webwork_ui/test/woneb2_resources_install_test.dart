// The installs a composition root makes before its first widget, and the
// scope it places once above the shell (webwork 05d_woneb2):
// webworkInstallAuthorization installs Tom Core's catalogue adapter over an
// assembled authorization file, and WebworkResourcesScope rebuilds the
// subtree when the texts or the grades change.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show
        TomAuthState,
        TomAuthorization,
        TomCatalogueAuthorizationException,
        TomTextResourceProvider;
import 'package:tom_flutter_ui/tom_flutter_ui.dart' show TomFilledButton;
import 'package:tom_webwork_ui/tom_webwork_ui.dart';

/// An asset bundle answering one asset from memory.
class _OneAsset extends CachingAssetBundle {
  _OneAsset(this.path, this.text);

  final String path;
  final String text;

  @override
  Future<ByteData> load(String key) async {
    if (key != path) throw StateError('no asset $key');
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(text)));
  }
}

const _asset = 'assets/resources/app_auth.json';

const _catalogue = {
  'demo': {
    'panel': {
      'goButton': {
        'tags': ['edit'],
      },
    },
  },
};

Map<String, Object?> _texts(String label) => {
  'demo': {
    'panel': {
      'goButton': {'label': label},
    },
  },
};

Future<void> _install({Map<String, Object?>? policy}) =>
    webworkInstallAuthorization(
      _asset,
      bundle: _OneAsset(
        _asset,
        jsonEncode({'catalogue': _catalogue, 'policy': ?policy}),
      ),
    );

/// The button under test, in its package's scope, below the scope.
Widget _app() => Directionality(
  textDirection: TextDirection.ltr,
  child: WebworkResourcesScope(
    child: Builder(
      builder: (context) => webworkInPackageScope(
        'demo',
        () => TomFilledButton(tomId: 'panel.goButton', onPressed: () {}),
      ),
    ),
  ),
);

void main() {
  setUp(
    () => TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(_texts('Go')),
    ),
  );
  tearDown(TomAuthorization.reset);

  test('WRES-1: without a policy an element has its package default', () async {
    await _install();
    expect(
      TomAuthorization.resolveAuth('demo.panel.goButton'),
      TomAuthState.full,
    );
  });

  testWidgets('WRES-2: a grade installed later takes the element away', (
    tester,
  ) async {
    await tester.runAsync(_install);
    await tester.pumpWidget(_app());
    expect(find.text('Go'), findsOneWidget);

    await tester.runAsync(
      () => _install(
        policy: {
          'roles': {
            '*': {
              'fallback': 'default',
              'paths': {'demo.panel.goButton': 'none'},
            },
          },
        },
      ),
    );
    await tester.pump();
    expect(find.text('Go'), findsNothing);
  });

  testWidgets('WRES-3: new texts are shown without rebuilding the root', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    expect(find.text('Go'), findsOneWidget);

    TomTextResourceProvider.setAppResourceProvider(
      TomTextResourceProvider.from(_texts('Los')),
    );
    await tester.pump();
    expect(find.text('Los'), findsOneWidget);
    expect(find.text('Go'), findsNothing);
  });

  test('WRES-4: a malformed file is refused, naming the asset', () async {
    await expectLater(
      webworkInstallAuthorization(
        _asset,
        bundle: _OneAsset(_asset, jsonEncode({'catalog': _catalogue})),
      ),
      throwsA(
        isA<TomCatalogueAuthorizationException>().having(
          (e) => e.path,
          'path',
          startsWith(_asset),
        ),
      ),
    );
  });
}

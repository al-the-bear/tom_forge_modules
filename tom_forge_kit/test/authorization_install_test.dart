// An application installs its assembled authorization file before its first
// widget (the workspace guideline `ui_authorization.md` section 7):
// forgeInstallAuthorization reads the asset and installs Tom Core's catalogue
// adapter, which grades by the package defaults without a policy and by the
// principal's roles with one.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tom_core_kernel_base/tom_core_kernel_base.dart'
    show
        TomAccessControlInformation,
        TomAuthState,
        TomAuthorization,
        TomCatalogueAuthorizationAdapter,
        TomCatalogueAuthorizationException,
        TomPrincipal,
        TomUser;
import 'package:tom_forge_kit/tom_forge_kit.dart';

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

final _catalogue = {
  'tool': {
    'actions': {
      'saveAction': {
        'tags': ['edit'],
      },
      'resetAction': {'default': 'disabled'},
    },
  },
};

TomPrincipal _principal(List<String> roles) => TomPrincipal(
  authenticated: true,
  user: TomUser(id: '1', username: 'ada'),
  aci: TomAccessControlInformation(roles: roles),
);

void main() {
  tearDown(TomAuthorization.reset);

  test(
    'AI-1: without a policy every element has its package default',
    () async {
      await forgeInstallAuthorization(
        _asset,
        bundle: _OneAsset(_asset, jsonEncode({'catalogue': _catalogue})),
      );
      expect(TomAuthorization.adapter, isA<TomCatalogueAuthorizationAdapter>());
      expect(
        TomAuthorization.resolveAuth('tool.actions.saveAction'),
        TomAuthState.full,
      );
      expect(
        TomAuthorization.resolveAuth('tool.actions.resetAction'),
        TomAuthState.disabled,
      );
    },
  );

  test('AI-2: with a policy the principal\'s roles grade', () async {
    TomPrincipal? principal;
    await forgeInstallAuthorization(
      _asset,
      bundle: _OneAsset(
        _asset,
        jsonEncode({
          'catalogue': _catalogue,
          'policy': {
            'roles': {
              'viewer': {
                'fallback': 'default',
                'tags': {'edit': 'read'},
              },
              '*': {'fallback': 'default'},
            },
          },
        }),
      ),
      principal: () => principal,
    );
    expect(
      TomAuthorization.resolveAuth('tool.actions.saveAction'),
      TomAuthState.full,
    );
    principal = _principal(['viewer']);
    expect(
      TomAuthorization.resolveAuth('tool.actions.saveAction'),
      TomAuthState.read,
    );
  });

  test('AI-3: a malformed file is refused, naming the asset', () async {
    await expectLater(
      forgeInstallAuthorization(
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

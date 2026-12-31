#!/bin/bash
# Inside the container, started by tom_webwork_app's test profile
# workspace-linux (`testkit -p WWAPP :test --profile workspace-linux`): the
# packages the two targets reach are unpacked at /src (testkit copies them in
# as an archive, closure: true), this payload is at /platform.
set -eo pipefail
cd /src

echo "== tom_webwork_workspace: flutter test"
(cd tom_ai/modules_forge/tom_webwork_workspace && flutter pub get >/dev/null && flutter test --reporter compact 2>&1 | tail -15)

echo "== tom_webwork_app on Linux: the integration test under Xvfb"
cd app_webwork/tom_webwork_app
flutter pub get >/dev/null
export DISPLAY=:99
Xvfb :99 -screen 0 1600x1000x24 >/dev/null 2>&1 &
sleep 1
dbus-run-session -- flutter test \
  integration_test/wonetestb15_workspace_platform_test.dart -d linux \
  --dart-define=WEBWORK_PICKER_ANSWER=/platform/answer_picker.sh 2>&1 | tail -80
echo "trash after the app run:"
find "$HOME/.local/share/Trash/files" -maxdepth 1 | sort

#!/bin/bash
# Inside the container. The packages the two targets reach (closure.py, run
# on the host) arrive as the archive /packages.tar and are unpacked into
# /work, so this run's build state never reaches the host's checkout.
set -eo pipefail
mkdir -p /work
tar -xf /packages.tar -C /work
cd /work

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

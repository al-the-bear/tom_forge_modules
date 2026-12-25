# Configuration Reference

The configuration tom_web_build_probe reads besides what its callers pass
(`registerWebBuildTest`'s `id`, `appDirectory` and `because`).

## Environment variables

| Variable | Read by | Meaning |
| --- | --- | --- |
| `TOM_SKIP_WEB_BUILD` | `webBuildSkipReason` | `1` skips the web build test for a tight inner loop; the skip reason says to unset it. Any other value, or unset, runs the build: the test is on by default. |
| `FLUTTER_ROOT` | `registerWebBuildTest`, `webBuildSkipReason` | The Flutter SDK the test builds with (`<FLUTTER_ROOT>/bin/flutter`); `flutter test` sets it. Unset, or not pointing at a `flutter` executable, the test is skipped with a reason that says so. |

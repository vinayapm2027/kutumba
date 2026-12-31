# Kutumba

An offline family financial inventory for Android and iOS. This first engineering trial asks whether two people can exchange a record and its supporting image directly, then each reopen them without the other phone.

**Use fictional data only.** This version accepts one fixed, public sample loan and a matching PNG. It cannot import personal information. Anyone with access to an unlocked trial device can read the sample. There is no production vault, identity management, backup, OCR, or account recovery yet.

## Try the two-phone drill

1. Install the trial build on two test phones. Launch both and leave one empty. On the other, tap **Add sample loan**. Open **Start here** and check the statement.
2. Put both devices on the same private Wi-Fi network. For an offline test, use a router disconnected from the internet and switch off mobile data. Leave Wi-Fi on. Guest networks that isolate clients will prevent sync.
3. Choose **Sync now** on both phones. Tap **Host sync** on one. Enter the displayed IPv4 address on the other and tap **Join sync**. Allow local network access on iOS when prompted.
4. Compare all four groups of characters side by side. If they differ or the wrong device connects, cancel. If they match, tap **Codes match** on both phones. Leave both apps open. Confirm both screens report success.
5. Switch off the first phone. Reboot the second, disconnect it from Wi-Fi and reopen Kutumba. Find the ₹26,400 payment due 5 February 2027, the paper folder location, contact and matching statement within a minute.
6. Reverse the phone roles and repeat. Sync again and check there is still one loan. For a fresh transfer, use a clean trial install on the receiving phone. Repeat with an interrupted exchange and make sure a retry succeeds.

The host is a temporary connection role. Either person can initiate a session and both receive the same record. When the phones are apart, the last successful exchange is the most recent shared state known to this device.

## Build and test

Use Flutter 3.50.4, Dart 3.14.4 and the committed dependency lockfile. Android uses JDK 17 and SDK 36. The Windows Gradle launcher can mishandle ampersands in folder names. Use a simple checkout path. The build tools and initial installation can require internet access.

    flutter pub get --enforce-lockfile
    dart analyze --fatal-infos
    dart run test:test test/sample_test.dart test/exchange_test.dart
    flutter test --no-pub test/ui_test.dart
    flutter build apk --release --target-platform android-arm64

Allow the release build to regenerate the native plugin list. Skipping this step with `--no-pub` after a debug build can leave test-only plugins in the Android release configuration.

The APK uses a local test signing key and a trial application ID. Do not distribute it as a production release. On macOS with Xcode, run the following for a simulator build.

    flutter build ios --simulator --debug

With an iOS simulator booted, use its device ID to run the on-device checks.

    flutter test --no-pub -d <simulator-id> integration_test/continuity_test.dart

The Mobile trial workflow uses a standard Intel Mac with iOS 18.6 for pushes. For an Apple silicon run with iOS 26.2, open **Actions → Mobile trial → Run workflow** and select `macos-15`. Both configurations use Xcode 26.3 and simulate an iPhone 15.

These checks open the app, save the sample, recreate the app controller, read through the native storage channel, and verify the emergency details and statement. They also exercise the platform TLS implementation using two loopback connections on the same device. A successful run is independent of the separate two-phone drill.

On GitHub Actions, the simulator first launches the ordinary app. A separate test build then runs the same suite directly on the simulator. This avoids waiting for discovery of the Dart VM service through the simulator log stream. The host reads an atomic report from the test app's sandbox. Both named tests must pass on the current launch within three minutes. A missing, stale or incomplete report fails the job. The test entry point is separate from the app shipped to users.

A physical iPhone needs a signed device build. A simulator app cannot be installed on an iPhone. For local development select a signing team and unique application identifier in Xcode. Test serving and joining on physical devices. A simulator cannot validate the real Wi-Fi permission flow.

To prepare a device build for local signing, choose **Actions → iPhone trial package → Run workflow** on a reviewed commit. Download `iphone-arm64-unsigned` within seven days and extract the outer ZIP once to get `Kutumba-Trial-iphoneos.ipa`. The workflow checks the iPhone platform, ARM64 binaries and sample statement. You must sign the IPA locally before it can run. Keep Apple credentials, certificates and provisioning profiles off GitHub.

## Scheduled iOS retries

**Retry iOS trial** checks GitHub Actions every three hours at 00:17, 03:17 and so on in UTC. It also checks the result when **Mobile trial** finishes on `main`. Only a scheduled or manual retry can request another build. An active trial prevents a duplicate. Each retry requests just the iOS checks and alternates between the standard Apple silicon and Intel runners.

Success requires the same Mac job on the current `main` commit to pass the build, iPhone 15 launch and integration tests. The workflow mentions the repository owner in one public GitHub issue with the commit and job link, then disables **Retry iOS trial**. The issue serves as a receipt if the workflow is interrupted. The regular push and pull request checks stay enabled.

The retry workflow runs on GitHub without a local computer. Its token can read the repository, manage Actions and create issues. It never runs pull request code or downloads build artifacts. Use **Actions → Retry iOS trial** to stop the schedule manually. Run its decision tests with `node --test .github/scripts/ios-retry.test.mjs`.

## How this trial works

- The app opens a single-use TLS connection on TCP port 47382 only during a user-initiated session. No broker, public discovery service, hosted database, bank connection or remote inference service is configured.
- Each device uses a private IPv4 Wi-Fi address. This trial accepts peers in the same private /24 range only, with a matching first three address components. It does not resolve hostnames. IPv6-only networks, larger subnets with different prefixes and some manufacturer-specific interface names are outside this trial.
- The host generates a new in-memory certificate per session. Both people must compare the 16 displayed hexadecimal characters from its SHA-256 fingerprint in person. This provisional trust model has no permanent device identity. It requires independent review before any real records are supported.
- Both sides validate the exact record fields and PNG digest before replacing the local file. Each writes its local copy and sends a receipt. A missing receipt leaves a pending change. Repeating an exchange cannot duplicate the single immutable sample.
- The sample is stored as plain JSON in a private application directory excluded from routine backups where supported. The image is embedded in the JSON and also bundled as a public fixture. These copies have no app-level encryption at rest. The operating system can make copies independently.
- Android requires the INTERNET permission for local TCP sockets. This permission is broader than the intended traffic. Inspect release traffic with and without internet access before wider testing. Debug builds can include development services.

Passing automated checks does not establish that both physical devices can exchange records. Record physical sign-off only after the offline drill succeeds on each phone. Never include personal statements, real banking identifiers, local addresses, signing material or backups in issues, tests, logs or pull requests.

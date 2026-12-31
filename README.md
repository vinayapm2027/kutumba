# Kutumba

An offline financial inventory trial for two people on Android and iOS. Either person can add, find, edit and archive assets and liabilities. Both get a complete local copy of the last confirmed exchange. An owner label describes the holding and never limits either partner's access.

**Fictional data only.** Version 0.2 accepts typed text. Use invented information, never real balances, account numbers, statements, credentials or contact details. Anyone who can open the trial on an unlocked device can read the inventory. Recovery, permanent device pairing, app unlock, custom attachments and assisted filing are pending. Losing the app or device key can lose the local copy.

## Try the two-phone drill

1. Install version 0.2 on both phones. A 0.1 phone cannot exchange with 0.2. The old public fixture is read on update if its storage is still present. A different Android trial signing key can require reinstalling, which erases local data.
2. Choose **Add record**. On one phone create a fictional credit card called Travel, owned jointly, in the Red file. Enter 45000 as the outstanding balance, 3500 as the payment, a date, payment method, handler and contact. On the other phone add a Deposit called Reserve, owned by Asha, at Oak Demo Bank, in the Green folder. Leave its balance unknown. **Add sample loan** separately to test the bundled statement. Only this fixed sample has an image.
3. Disconnect a private router from the internet and turn off mobile data. Keep both phones on its Wi-Fi, with the same first three IPv4 address components. Guest networks that isolate clients prevent exchange.
4. Choose **Sync now** on both. Tap **Host sync** on one. Enter its displayed address on the other and tap **Join sync**. Allow local network access. Compare all four code groups in person. Cancel on any mismatch. If identical, tap **Codes match** on both and keep both apps open until both say **Sync complete**.
5. Switch off the first phone. Reboot the second with Wi-Fi off. In under a minute, use **Start here** to find the earliest recorded payment, its method, documents and contact. Search for Oak Demo Bank and verify the separately owned deposit. Check the statement from the Joint home loan. Swap phones and repeat. Try large text, TalkBack and VoiceOver.
6. Change the same location differently on each phone before a new exchange. Both versions should appear under **Review**. Compare them and choose one whole version, then sync again. Archive a manual record, sync and restore it from **Archived**. Check that repeated sync produces no extra copies.

Only the device you edit knows about a change until it is exchanged. The home screen hides balances and distinguishes pending changes from the last successful exchange. A past due date requires checking whether payment actually happened.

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

These checks open the app, save the sample, recreate the app controller, read through the native storage channel, and verify the emergency details and statement. They also exercise TLS over loopback and save, reopen and check rejection of a modified encrypted manual inventory. A successful run is independent of the separate two-phone drill.

On GitHub Actions, the simulator first launches the ordinary app. A separate test build then runs the same suite directly on the simulator. This avoids waiting for discovery of the Dart VM service through the simulator log stream. The host reads an atomic report from the test app's sandbox. All three named tests must pass on the current launch within three minutes. A missing, stale or incomplete report fails the job. The test entry point is separate from the app shipped to users.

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
- Both sides validate the field schema and fixed sample digest. The trial uses stable identifiers and hashes of canonical revisions. Independent records merge. Concurrent versions of a record, including an archive versus an edit, stay visible for review. A choice supersedes both copies. There is no recoverable edit history. Separately entering the same item creates two records.
- An exchange records a pending copy before acknowledging a digest of the complete merged payload. A missing receipt leaves the change pending. Retrying does not duplicate the same revision. Limits are 200 manual versions including archived and disputed copies, 256 ancestor hashes per record and 2,000,000 bytes including the storage envelope.
- The app stages encrypted data before replacing the inventory file in its private directory. Device-local AES-GCM uses Android Keystore on Android and CryptoKit with an unlocked, device-only Keychain item on iOS. A bad file or unavailable key stops loading. The old public sample file can remain in plaintext. There is no independent recovery key, encrypted backup, biometric gate or security review yet.
- Currency options are INR, USD, GBP and EUR. Amounts have at most two decimal places, use no floating point arithmetic and stay separate from payments. Dates use YYYY-MM-DD. Home search covers name, owner, type, location, institution and last four digits.
- Android requires the INTERNET permission for local TCP sockets. This permission is broader than the intended traffic. Inspect release traffic with and without internet access before wider testing. Debug builds can include development services.

Repeat the physical drill for every release. Simulator and loopback checks cannot verify real Wi-Fi or the one-minute task. Never include personal statements, real banking identifiers, local addresses, signing material or backups in issues, tests, logs or pull requests.

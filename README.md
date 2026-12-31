# Kutumba

An offline financial inventory trial for two people on Android and iOS. Either person can add, find, edit and archive assets and liabilities. Both get a complete local copy of the last confirmed exchange. An owner label describes the holding and never limits either partner's access.

**Fictional data only.** Version 0.4.3 adds an Android Screenshots shortcut, local Images and Downloads support, and single-fund review. Use invented information, never real balances, account numbers, statements, credentials or contact details. Anyone who can open the trial on an unlocked device can read the inventory. Permanent device pairing, app unlock and independent security review are pending. The encrypted backup and restore features are experimental.

## Phase 4 · File a screenshot

**Kutumba Filing** installs alongside the older Kutumba Trial with a separate application identifier, private store and sync handshake. Keep the older trial intact. Android builds of Filing from separate jobs can have different signing keys. Before replacing a Filing installation with records, verify backups and the offline reader. Pair only two 0.4 trials. This version accepts earlier portable backups on an empty installation. A file containing new screenshot data requires the 0.4 app or [updated offline reader](tools/recovery-reader.html).

1. Install the trial and turn off internet access before first launch. Open **File a screenshot**. Use **Try this example** for a fixed deposit, credit card, home loan, investment portfolio or mutual fund. The sample pixels go through the same native reader as your selected image.
2. Try a new, fictional local PNG, JPEG or still WebP with **Choose local image**. Android accepts local device storage, system Images and local Downloads. On Android 8 and above **Open Screenshots folder** requests Pictures/Screenshots as the starting folder. If your phone uses another path, try the device storage side menu and DCIM/Screenshots. The backup file picker remains restricted to device storage and removable drives. On iOS, allow selected photos and choose an authorized on-device image. A cloud-only, unavailable, animated, oversize or unsupported image can be rejected. No camera, PDF or live account connection is included. The trial limits inputs to 12 MB, 12 megapixels and 6,000 pixels on either side.
3. Drag to crop a single holding. Use **Hide** to cover identifiers before choosing **Read on this phone**. The reader receives only a fresh JPEG of the selected pixels. Inspect the resulting preview for sensitive details. The original file remains where you selected it. The operating system and third-party photo services can have independent copies.
4. Compare the evidence and selectively check each suggestion. Review the destination first. Updating a holding preserves unselected fields, except that changing just one half of an amount/date pair clears the other for review. The owner, document location and final name are yours to enter. Unsupported currency, unclear dates, conflicting values and low recognition confidence can leave fields empty. A clear-looking suggestion can still be wrong.
5. The default retains details and a SHA-256 fingerprint of the input file. Enable **Keep edited image** only for the exact displayed image. Each record holds at most one current JPEG. Replacing or removing it leaves any prior backups unchanged. **Review record** opens the editable draft. **Save record → Confirm and save** commits it. Going back before confirmation discards the uncommitted changes when you leave the filing flow.
6. Import the same file again. Its fingerprint should prevent a second local copy, including after archiving. Different crops or re-encoded originals may have different fingerprints. Compare possible matches. If two partners link identical bytes to different existing holdings while offline, both are flagged for review after sync.
7. Sync to the other 0.4 phone on private Wi-Fi. Reopen the attachment offline. Verify two USB copies and try a restore on an empty test installation. Check the same file in the offline reader. Repeat with image retention disabled.

Amounts require a recognized INR, Rs or ₹ marker. The value may appear immediately below its label. If the main pass misses a currency sign, Kutumba looks for a distinct ₹ shape in the edited image and reads the adjacent digit strips separately on the phone. The extra pass needs an exact, unique numeric match between the two readings. Unclear shapes, too many values, low confidence, repeated numbers or conflicting digits can leave a field empty. For example, ₹22,300 once read as 222,300. The app never automatically removes that extra digit. This check does not establish the accuracy of a proposed number or name.

For a Coin-style screen, choose **Single fund details** to practise. Use a single holding with both labels and values visible. Current amount is the proposed balance. Invested amount, P&L, XIRR, NAV and units are excluded. The example uses invented values and no broker connection. See [Zerodha’s fund detail descriptions](https://support.zerodha.com/category/mutual-funds/understanding-mutual-funds/getting-started-with-coin/articles/tracking-portfolio-coin-app).

Use **Check the edited image** on the record form to zoom in before entering any missing value. This also works with image retention off. The additional strips are temporary and never included in the inventory, a sync or a backup.

The app runs [Tesseract4Android](https://github.com/adaptech-cz/Tesseract4Android/tree/4.9.0) with the bundled [English LSTM model](https://github.com/tesseract-ocr/tessdata_fast) on Android and [Apple Vision](https://developer.apple.com/documentation/vision/vnrecognizetextrequest) on iOS. An English label parser separates balances from instalments, credit limits from debt, and current values from invested cost. Inference runs locally. No generative service, remote model, user analytics or external recognition endpoint is configured. The Android build includes the corresponding Tesseract, Leptonica, PNG and JPEG notices under assets/ocr-notices. The English model is distributed under Apache 2.0.

## Try the two-phone drill

1. Use the separate 0.4 trial on both phones. Do not uninstall earlier trials. Different Android build keys can prevent in-place updates.
2. Choose **Add record**. On one phone create a fictional credit card called Travel, owned jointly, in the Red file. Enter 45000 as the outstanding balance, 3500 as the payment, a date, payment method, handler and contact. On the other phone add a Deposit called Reserve, owned by Asha, at Oak Demo Bank, in the Green folder. Leave its balance unknown. **Add sample loan** separately to test the bundled statement. This fixed sample has its own bundled image.
3. Disconnect a private router from the internet and turn off mobile data. Keep both phones on its Wi-Fi, with the same first three IPv4 address components. Guest networks that isolate clients prevent exchange.
4. Choose **Sync now** on both. Tap **Host sync** on one. Enter its displayed address on the other and tap **Join sync**. Allow local network access. Compare all four code groups in person. Cancel on any mismatch. If identical, tap **Codes match** on both and keep both apps open until both say **Sync complete**.
5. Switch off the first phone. Reboot the second with Wi-Fi off. In under a minute, use **Start here** to find the earliest recorded payment, its method, documents and contact. Search for Oak Demo Bank and verify the separately owned deposit. Check the statement from the Joint home loan. Swap phones and repeat. Try large text, TalkBack and VoiceOver.
6. Change the same location differently on each phone before a new exchange. Both versions should appear under **Review**. Compare them and choose one whole version, then sync again. Archive a manual record, sync and restore it from **Archived**. Check that repeated sync produces no extra copies.

Only the device you edit knows about a change until it is exchanged. The home screen hides balances and distinguishes pending changes from the last successful exchange. A past due date requires checking whether payment actually happened.

## Backup and recovery

Either partner can work alone. Use invented records and a trial-only paper code. Sync first if both phones are available. Check **Review** and **Start here**. Each backup includes this phone's records, archived and conflicting versions and any bundled example statement. A file cannot include edits that stayed only on a different phone.

1. On one phone open **Backup & recovery → Make a new paper code**. Handwrite the same nine groups on two cards. Choose **Hide and confirm code** and retype the groups in order, without the row numbers. Keep the cards sealed separately, away from the drives and accessible to either partner. Never photograph, send or upload them. Anyone with one matching card and file can read everything.
2. Choose **Save encrypted copy**. Save a dated file on each of two separate USB drives A and B. For later backups use **Back up with paper code** and the same card. Keep earlier known-good copies until replacements are checked. A new card cannot open earlier files or revoke the old card.
   - **Android** — Choose a drive from the local storage side menu. If your USB provider is unsupported, use device storage and copy the encrypted file with the system file manager. Avoid cloud folders.
   - **iOS** — In Files, open **On My iPhone → Kutumba Filing → Backups**. Copy the new file to A and B in turn. After both writes succeed remove only the temporary handoff file. To check a drive, copy its file back to Backups. Keep each drive's copy distinct. On a new installation tap **Open a backup** once to create the folder.
3. Eject and reconnect each drive separately. Choose **Open a backup**, select the file from that drive, type the code and **Verify and preview**. Compare date, pending changes, record names and totals. On a matching phone confirm A or B only for the physical drive just read. Have each person try their own handwritten copy. Store the drives in different places. The local checks track content changes. They cannot identify physical drives or tell if a drive later failed.
4. Repeat after material changes and rehearse periodically. A valid old file can still be opened. A bad code, damaged file or unsupported version should never replace live records. Try the other drive or an earlier copy.

**One phone missing.** Back up the survivor before changing it. Check for newer information on the drives. Use in-person sync to copy the survivor to an empty replacement. If a backup has additional edits, first restore it onto that empty phone, then sync and review conflicts. Never approve a session with the missing phone. Kutumba cannot erase its existing data remotely.

**Both phones missing.** Use one drive and the matching card. Compare the available previews and restore the most complete valid file on one fresh installation with **Restore to empty phone → Restore now**. The app stages and reopens the device-encrypted copy before installing it. Verify **Start here**, archived records and the statement offline. Then sync with the second empty phone and check both new backups. A prior sync receipt never counts as a new exchange. Keep differing files for separate inspection. There is no online reset or recovery of changes absent from all surviving copies.

**No working app or expired signing.** Keep a trusted local copy of the [standalone reader](tools/recovery-reader.html) ahead of time. On a trusted offline computer open the HTML file from disk in a browser with Web Crypto support. Choose the backup and type the card. The reader verifies and displays records without app installation. Clear the page and close the browser when finished. Treat the reader as executable software and never enter a code into an untrusted page.

**Portable format v1.** A random 32-byte secret is encoded as eight groups of eight hexadecimal digits and a ninth transcription check (first four bytes of SHA-256). Each file uses a separate HKDF-SHA256 key with a fresh 32-byte salt and the UTF-8 context `Kutumba offline backup v1`. The authenticated header is `KUTUMBA1`, salt and a 12-byte nonce, followed by AES-256-GCM ciphertext and a 16-byte tag. Encrypted JSON includes creation time, source sync status and an inventory in schema 2 or 3. Schema 3 includes up to 64 source fingerprints per imported record and optionally a JPEG up to 460,000 bytes with its digest. Maximum file size is 8,001,024 bytes. File sizes, filenames and filesystem dates are visible. The app retains only a card check value in local encrypted verification records. There is no code escrow. If a card goes missing while a phone still works, make a new card, replace and verify both backups and secure any old files.

## Build and test

Use Flutter 3.50.4, Dart 3.14.4 and the committed dependency lockfile. Android uses JDK 17 and SDK 36. The Windows Gradle launcher can mishandle ampersands in folder names. Use a simple checkout path. The build tools and initial installation can require internet access.

Android build machines also need Node 22+ for the pinned OCR downloads. The prepare step checks each artifact before writing to the ignored build input folders. Use `node tools/prepare-ocr.mjs --offline` to check an already prepared workspace.

    node tools/prepare-ocr.mjs
    flutter pub get --enforce-lockfile
    dart analyze --fatal-infos
    dart run test:test test/sample_test.dart test/exchange_test.dart test/backup_test.dart test/filing_test.dart
    dart run tools/recovery_drill.dart
    flutter test --no-pub test/ui_test.dart
    flutter build apk --release --target-platform android-arm64

The Offline Android integration workflow disables Wi-Fi and cellular data and enables airplane mode in a disposable Android 15 emulator before the first app launch. It exercises device protection, loopback exchange, recovery and the native reader with five fictional statements and a separate dark rupee example. It also places a fictional fund PNG in the emulator’s local Screenshots folder and selects it through the system chooser with both entry points. Manufacturer-specific picker behaviour, USB-C and real Wi-Fi exchange still require physical tests.

The recovery drill requires Node.js 22 or later. It creates two temporary file copies, damages one, reopens the other, checks conflict preservation and exercises the exact HTML reader decoder using Web Crypto. It cannot test physical USB storage.

Allow the release build to regenerate the native plugin list. Skipping this step with `--no-pub` after a debug build can leave test-only plugins in the Android release configuration.

The APK uses a local test signing key and a trial application ID. Do not distribute it as a production release. On macOS with Xcode, run the following for a simulator build.

    flutter build ios --simulator --debug

With an iOS simulator booted, use its device ID to run the on-device checks.

    flutter test --no-pub -d <simulator-id> integration_test/continuity_test.dart

The Mobile trial workflow uses a standard Intel Mac with iOS 18.6 for pushes. For an Apple silicon run with iOS 26.2, open **Actions → Mobile trial → Run workflow** and select `macos-15` or `macos-26`. The iPhone package workflow also accepts either runner if the Intel queue is full. All configurations use Xcode 26.3 and simulate an iPhone 15.

These checks open the app, save the sample, recreate the app controller, read through the native storage channel, and verify the emergency details and statement. They also exercise TLS over loopback and save, reopen and check rejection of a modified encrypted manual inventory. A fourth check reopens an encrypted file in the iOS handoff directory and restores to separate device storage. A successful run is independent of the separate two-phone drill.

On GitHub Actions, the simulator first launches the ordinary app. A separate test build then runs the same suite directly on the simulator. This avoids waiting for discovery of the Dart VM service through the simulator log stream. The host reads an atomic report from the test app's sandbox. A fifth check reads newly rendered loan and fund images through native Vision. All five named tests must pass on the current launch within three minutes. A missing, stale or incomplete report fails the job. The test entry point is separate from the app shipped to users.

A physical iPhone needs a signed device build. A simulator app cannot be installed on an iPhone. For local development select a signing team and unique application identifier in Xcode. Test serving and joining on physical devices. A simulator cannot validate the real Wi-Fi permission flow.

To prepare a device build for local signing, choose **Actions → iPhone trial package → Run workflow** on a reviewed commit. Download `iphone-arm64-unsigned` within seven days and extract the outer ZIP once to get `Kutumba-Trial-iphoneos.ipa`. The workflow checks the iPhone platform, ARM64 binaries and sample statement. You must sign the IPA locally before it can run. Keep Apple credentials, certificates and provisioning profiles off GitHub.

## Scheduled iOS retries

The older one-time notification workflow applies to main. Its completed run remains disabled. The temporary Phase 3 retry is restricted to its own revision on main. A push to this filing branch requests a separate unsigned phone build and simulator checks.

**Retry iOS trial** checks GitHub Actions every three hours at 00:17, 03:17 and so on in UTC. It also checks the result when **Mobile trial** finishes on `main`. Only a scheduled or manual retry can request another build. An active trial prevents a duplicate. Each retry requests just the iOS checks and alternates between the standard Apple silicon and Intel runners.

Success requires the same Mac job on the current `main` commit to pass the build, iPhone 15 launch and integration tests. The workflow mentions the repository owner in one public GitHub issue with the commit and job link, then disables **Retry iOS trial**. The issue serves as a receipt if the workflow is interrupted. The regular push and pull request checks stay enabled.

The retry workflow runs on GitHub without a local computer. Its token can read the repository, manage Actions and create issues. It never runs pull request code or downloads build artifacts. Use **Actions → Retry iOS trial** to stop the schedule manually. Run its decision tests with `node --test .github/scripts/ios-retry.test.mjs`.

## How this trial works

- The app opens a single-use TLS connection on TCP port 47382 only during a user-initiated session. No broker, public discovery service, hosted database, bank connection or remote inference service is configured.
- Each device uses a private IPv4 Wi-Fi address. This trial accepts peers in the same private /24 range only, with a matching first three address components. It does not resolve hostnames. IPv6-only networks, larger subnets with different prefixes and some manufacturer-specific interface names are outside this trial.
- The host generates a new in-memory certificate per session. Both people must compare the 16 displayed hexadecimal characters from its SHA-256 fingerprint in person. This provisional trust model has no permanent device identity. It requires independent review before any real records are supported.
- Both sides validate the field schema and fixed sample digest. The trial uses stable identifiers and hashes of canonical revisions. Independent records merge. Concurrent versions of a record, including an archive versus an edit, stay visible for review. A choice supersedes both copies. There is no recoverable edit history. Separately entering the same item creates two records.
- An exchange records a pending copy before acknowledging a digest of the complete merged payload. A missing receipt leaves the change pending. Retrying does not duplicate the same revision. Limits are 200 manual versions including archived and disputed copies, 256 ancestor hashes per record and 8,000,000 bytes including the storage envelope.
- The app stages encrypted data before replacing the inventory file in its private directory. Device-local AES-GCM uses Android Keystore on Android and CryptoKit with an unlocked, device-only Keychain item on iOS. A bad file or unavailable key stops loading. The old public sample file can remain in plaintext. Portable backups use a separate paper code. A biometric gate and independent security review are pending.
- Currency options are INR, USD, GBP and EUR. Amounts have at most two decimal places, use no floating point arithmetic and stay separate from payments. Dates use YYYY-MM-DD. Home search covers name, owner, type, location, institution and last four digits.
- Android requires the INTERNET permission for local TCP sockets. This permission is broader than the intended traffic. Inspect release traffic with and without internet access before wider testing. Debug builds can include development services.

Repeat the physical drill for every release. Simulator and loopback checks cannot verify real Wi-Fi or the one-minute task. Never include personal statements, real banking identifiers, local addresses, signing material or backups in issues, tests, logs or pull requests.

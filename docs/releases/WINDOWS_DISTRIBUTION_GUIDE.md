# Windows Distribution & Signing Evaluation Guide

**Application:** Activity & Learning Tracker (`v1.0.0+1`)  
**Current Artifact:** `dist/activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip` (unsigned)

---

## Option A — Unsigned Portable `.zip` (Verified Current Distribution)

### Package Contents & Data Paths
- Extracts cleanly to any user-writable directory and runs directly via `activity_learning_tracker.exe` alongside `flutter_windows.dll`, `sqlite3mc.dll`, `data/`, `LICENSE`, `THIRD_PARTY_NOTICES.md`, `RELEASE_NOTES.md`, and `USER_GUIDE.md`.
- User data persists safely outside volatile `%TEMP%` under **`%LOCALAPPDATA%\ActivityLearningTracker\`** (`alt_main_db.sqlite`, `alt_backups\`, `alt_attachments\`).
- `scripts/windows_installer.iss` (`VersionInfoVersion`, `CloseApplications=yes`, `MinVersion=10.0`, `PrivilegesRequired=lowest`) and fail-closed `scripts/sign_and_package_windows.ps1` prepare optional per-user Inno Setup packaging and Authenticode signing without modifying user data directories on upgrade or uninstall.

### User Verification & SmartScreen Guidance
1. Always verify the archive digest against `dist/SHA256SUMS.txt` before extracting:
   ```powershell
   Get-FileHash .\activity_learning_tracker-v1.0.0+1-windows-x64-portable.zip -Algorithm SHA256
   ```
2. **Unsigned Binary Disclosure:** Because no Authenticode code-signing certificate is attached (`Authenticode: Not Signed`, `SIGNING_STATUS=UNSIGNED`), Windows SmartScreen ("Windows protected your PC") is expected on first launch until either a signed release is published or Windows reputation builds cleanly.
3. **CI-Compiled Plugins & Local Policy (`ADR-0013`):** With Windows Developer Mode **OFF** on this local host, native C++ plugin builds (`flutter_local_notifications`, `flutter_secure_storage`, `file_picker`, `url_launcher`, `audioplayers`) compile via `windows-latest` CI (`ci.yml`), while `InAppFallbackNotificationAdapter`, Win32 DPAPI FFI database key protection, and RAM-only `AiSessionKeyVault` operate cleanly without Dev Mode.

---

## Option B — Signed Windows Distribution (Technical Requirements)

When organizational signing is authorized in the future:

1. **Certificate Procurement:** Obtain a publicly trusted Code Signing certificate (EV Code Signing, Azure Trusted Signing, or HSM/FIPS 140-2 Level 2 token-backed OV Code Signing per CA/B Forum rules — **never** self-signed certificates for public release).
2. **Private-Key Protection:** Keep signing private keys inside hardware tokens or HSM/cloud KMS (never store `.pfx` keys or passwords in Git, repo workspace, or plaintext CI env vars).
3. **Automated Fail-Closed Pipeline (`scripts/sign_and_package_windows.ps1`):**
   - Refuses to proceed unless `-CertSha1` / `$env:ALT_CODESIGN_CERT_SHA1` is provided or `-AllowUnsigned` is passed explicitly (`SIGNING_STATUS=UNSIGNED`).
   - Signs bottom-up (`*.dll` -> `activity_learning_tracker.exe` -> `*-setup.exe` when `-BuildInstaller` runs with `ISCC.exe`) via Windows Kits 10 `signtool.exe` (`/fd SHA256 /tr http://timestamp.digicert.com /td SHA256`) and runs `signtool verify /pa /v` after each file.
4. **Lifecycle Management:** Enforce RFC 3161 timestamping (so signatures stay valid after cert expiry), track annual renewal dates, and publish revocation/advisory notices cleanly in `SECURITY.md` if key compromise ever occurs.

---

## Option C — Future Installer Evaluation: Inno Setup vs. WiX Toolset

Neither `iscc.exe` (Inno Setup) nor `candle.exe`/`light.exe` (WiX) is provisioned on this local Windows host (`winget` is also unavailable locally), so installer compilation has not executed locally yet. To allow free, reproducible installer builds on `windows-latest` CI without slowing push builds, `.github/workflows/ci.yml` includes a manual `workflow_dispatch` input (`build_windows_installer=true`) that installs `innosetup` via Chocolatey and compiles `scripts/windows_installer.iss` cleanly as an explicitly unsigned `windows-x64-installer-unsigned` artifact. Comparison:

| Criterion | Inno Setup (`.exe`) | WiX Toolset (`.msi`) |
|---|---|---|
| **Maintenance Complexity** | Low (single readable `.iss` Pascal/INI script) | Moderate-High (XML WXS schema, component GUID rules) |
| **Per-User vs Per-Machine Install** | Built-in `PrivilegesRequired=lowest` / `overridesdialog` | MSI `InstallScope="perUser"` or `perMachine` (GPO/Intune friendly) |
| **Data Preservation on Uninstall/Upgrade** | Easy explicit control (`AppData` untouched unless opted out; never bundles DB) | Preserves `%LOCALAPPDATA%\ActivityLearningTracker` cleanly outside install dir |
| **Upgrade Behavior** | Clean in-place upgrade over previous `AppId` | Strict `MajorUpgrade` table versioning rules |
| **Dependency Packaging** | Simple `Source: "Release\*"` glob bundling `sqlite3mc.dll` & `data\*` | Explicit `<File>`/`Heat` harvest of all 19+ runtime files |
| **Silent Installation** | `/VERYSILENT /NORESTART /CURRENTUSER` | Standard enterprise `msiexec /i pkg.msi /qn` |
| **Accessibility** | Native Win32 wizard supports Narrator/keyboard cleanly | Native Windows Installer / Burn standard controls |
| **Authenticode Signing** | Built-in `SignTool=` directive signs uninstaller & setup `.exe` cleanly | Clean `signtool` integration for `.msi` and Burn bundles |
| **Recommendation** | **Recommended** for free standalone per-user desktop distribution without admin prompts | **Recommended** later if enterprise `.msi` / Intune deployment is requested |

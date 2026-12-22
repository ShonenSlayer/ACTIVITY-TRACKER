# Security Policy

## Reporting a Vulnerability

Please do **not** open public GitHub issues for suspected security vulnerabilities, local data-exposure bugs, or cryptographic issues.

Report vulnerabilities privately through the repository's GitHub Security Advisories workflow (once hosted) or via the designated maintainer security contact once configured.

> Note: No public email address or external intake endpoint is configured yet for this local repository. Do not invent or publish unverified contact addresses.

## Security Commitments

1. **Local-First Data Protection:** No mandatory external server, telemetry, or analytics SDK.
2. **No Secret Logging:** Passwords, tokens, encryption keys, private notes, journal entries, and sensitive attachments must never be written to logs.
3. **Explicit External Transmission:** Optional AI or future synchronization features are disabled by default and require explicit user opt-in and permission disclosure.
4. **Validated Imports & Attachments:** All external files (JSON, CSV, ICS, ZIP, attachments) must pass path-traversal, size, type, and schema validation before application.
5. **Release Gate:** No unresolved critical or high-severity vulnerability or critical data-loss defect is acceptable for release.

See [SECURITY_AND_PRIVACY.md](SECURITY_AND_PRIVACY.md) and [docs/security/THREAT_MODEL.md](docs/security/THREAT_MODEL.md) for detailed controls.

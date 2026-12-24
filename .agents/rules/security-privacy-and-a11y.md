---
trigger: always_on
---

# Security, Privacy & Accessibility Standards

1. **Zero Telemetry & Zero Secret Leakage:** Never add analytics, crash-reporting SaaS, ads, or telemetry SDKs. Never log encryption keys, tokens, API keys, private notes, journal entries, or unredacted host paths (`SensitiveDataRedactor` mandatory on surfaced errors).
2. **AI & External Egress Control:** Optional AI stays disabled by default (`externalTransmissionConsented == false`), RAM-only API keys (`AiSessionKeyVault`), explicit payload-category disclosure, and review-before-apply drafts. Never send private notes or attachments without explicit opt-in.
3. **Hostile Input & Portability Bounds:**
   - Enforce attachment caps (`25 MB`), canonical storage containment, and executable extension + PE/ELF/Mach-O magic-byte rejection.
   - Neutralize OWASP formula injection (`=`, `+`, `-`, `@`, tab, CR) on CSV/XLSX exports, sanitize HTML/Markdown imports, enforce ICS event limits (`<= 5000`), and keep strict Web CSP (`script-src 'self' 'wasm-unsafe-eval'`).
4. **Accessibility (WCAG 2.2 AA Target):**
   - Provide `AppSectionHeader` `headingLevel`, contextual `semanticLabel`s on repeated item action buttons, `Semantics(liveRegion: true)` on status/validation errors, `DataTable` alternatives alongside charts, keyboard traversal (`Tab`/`Shift+Tab`/`Alt+B`/`Ctrl+K`), reduced motion support, and overflow-free `0.85x`–`2.00x` text scaling across Light, Dark, and High-Contrast themes.
   - Never claim full human WCAG conformance until real screen-reader (Narrator/NVDA/TalkBack/VoiceOver) verification has been executed.

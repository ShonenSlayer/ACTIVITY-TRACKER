# ADR-0002: Configurable Product Identity & Apache-2.0 Licensing

- **Date:** 2026-12-13
- **Status:** Accepted

## Context

The public product name is undecided (`Everpath` is a provisional candidate only, pending trademark/domain checks). The specification also mandates that the product be free for ordinary users, prefer open-source dependencies and standards, and track all dependency licenses.

## Decision

1. Isolate all product branding strings, window titles, user-facing app names, and support metadata in a single `AppIdentityConfig` configuration unit rather than hardcoding `Everpath`.
2. License the repository under **Apache License 2.0** (`LICENSE`), providing permissive open-source use alongside explicit patent grants.
3. Prohibit analytics, advertising, or tracking SDKs and require a verified dependency license inventory prior to release.

## Consequences

- Final public branding can be swapped cleanly once naming, domain, and trademark checks are completed.
- All third-party pub packages must be checked for license compatibility with Apache-2.0.

# ADR-0008: Riverpod 3.5.0, GoRouter 18.2.0, Adaptive Shell, and Design System Baseline

**Status:** Accepted  
**Date:** 2026-12-13  
**Phase:** Phase 03 — Application Shell & Design System  

## Context

Phase 03 introduces application-wide state management, declarative routing across 12 planned destinations, a centralized design-token/theme system, configurable dashboard placement, universal persistence/offline/error states, WCAG 2.2 AA-aligned accessibility controls, and root-app offline PWA packaging, without introducing Windows C++ plugins blocked by host Developer Mode (ADR-0007).

## Decisions

1. **State Management & DI (`flutter_riverpod` `3.5.0`, MIT):**
   - Adopt `flutter_riverpod` (`ProviderScope`) as the single dependency and UI/app-state coordination mechanism (`appIdentityProvider`, `databaseOpenerProvider`, `themeSettingsProvider`, `storageBootstrapProvider`, `dashboardLayoutProvider`).
   - Keep `Notifier.build()` lifecycle callbacks (`ref.onDispose`) strictly free of `state` reads (tracking `_activeDb` directly in `StorageBootstrapNotifier` per Riverpod 3 lifecycle rules).
2. **Declarative Navigation (`go_router` `18.2.0`, BSD-3-Clause):**
   - Use `StatefulShellRoute.indexedStack` across all 12 `AppDestination` branches (`/home`..`/settings`) so tab/branch state persists across navigation and deep links resolve deterministically, with unknown routes redirecting to `/home`.
3. **Centralized Design System & Accessibility:**
   - Centralize tokens (`AppBreakpoints`, `AppSpacing`, `AppRadii`, `AppElevation`, `AppIconSizes`, `AppMotion`, `AppSemanticColors`) and `AppThemeFactory.build` supporting `System`, `Light`, `Dark`, and Light/Dark `High Contrast` palettes, 3 density modes (`Compact`, `Comfortable`, `Spacious`), 4 accent presets, composed OS + user text scaling (`0.85x`–`2.00x`), reduced motion (`MediaQuery.disableAnimations` + user toggle), `MaterialTapTargetSize.padded`, 48dp minimum button/nav heights, 3:1+ input border contrast, and `DataTable` chart alternatives.
4. **Offline PWA Service Worker (`web/offline_sw.js`, `CACHE_VERSION = 'alt-app-shell-v2'`):**
   - Pre-cache the complete CanvasKit (`canvaskit/canvaskit.*` and `canvaskit/chromium/canvaskit.*`), font/shader asset, Wasm SQLite (`sqlite3.wasm`, `drift_worker.js`), and shell files on install because first-load CanvasKit dynamic imports occur prior to initial `clients.claim()`.

## Consequences

- Zero Flutter C++ plugins added; Windows x64 release builds (`sqlite3mc.dll`) and Chrome Web (`wasm:opfsLocks`, `durable=true`) remain reproducible without Developer Mode.
- Widget/accessibility tests verify tap targets, labeled controls, contrast ratios, and `2.0x` text scaling cleanly across Light, Dark, and High-Contrast themes.
- Revisit plugin-based OS keyring/notifications only once Windows Developer Mode or CI platform targets are enabled.

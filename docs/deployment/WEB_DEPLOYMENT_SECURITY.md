# Web / PWA Production Deployment Security Guide

**Application:** Activity & Learning Tracker (`v1.0.0+1`)  
**Bundle:** `dist/activity_learning_tracker-v1.0.0+1-web-pwa.zip`  
**Service Worker:** `offline_sw.js` (`alt-app-shell-v4`)

---

## 1. Non-Negotiable Production Hosting Requirements

1. **HTTPS Everywhere:** Serve over HTTPS only (`http://localhost` / `http://127.0.0.1` permitted strictly for local verification). Service Workers (`offline_sw.js`) and `wasm:opfsLocks` require a secure context.
2. **HTTP Response Headers vs HTML `<meta>`:** Browser `<meta http-equiv="Content-Security-Policy">` in `web/index.html` enforces `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; connect-src 'self' blob: data:; object-src 'none'; base-uri 'self'; form-action 'self';`, removing `'unsafe-inline'` from `script-src` cleanly (all bootstrap scripts are externalized into `sw_register.js` and `flutter_bootstrap.js`). However, HTML `<meta>` **cannot** enforce framing or transport headers — your reverse proxy or CDN **must** send HTTP response headers:
   - `Content-Security-Policy`: include `frame-ancestors 'none';` alongside the strict directive set.
   - `X-Frame-Options: DENY` (legacy user-agent clickjacking fallback).
   - `X-Content-Type-Options: nosniff`.
   - `Strict-Transport-Security: max-age=31536000; includeSubDomains` (enable over HTTPS once TLS stability is verified).
   - `Referrer-Policy: no-referrer`.
   - `Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()`.
3. **Cache-Control Split:**
   - **Never cache long-term:** `/offline_sw.js`, `/sw_register.js`, `/version.json`, `/index.html`, `/flutter_bootstrap.js` -> `Cache-Control: no-cache, no-store, must-revalidate`.
   - **Static assets (`*.wasm`, `*.js`, fonts, icons):** standard cache headers alongside `alt-app-shell-v4` SW version bumps so client upgrades cannot leave mixed UI/schema artifacts.

---

## 2. Example Reverse-Proxy Configurations (Reference Templates)

### Nginx Reference Snippet
```nginx
server {
    listen 443 ssl http2;
    root /var/www/activity_learning_tracker;
    index index.html;

    add_header Content-Security-Policy "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; connect-src 'self' blob: data:; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none';" always;
    add_header X-Frame-Options "DENY" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
    add_header Referrer-Policy "no-referrer" always;
    add_header Permissions-Policy "camera=(), microphone=(), geolocation=(), payment=(), usb=()" always;

    location ~* ^/(index\.html|offline_sw\.js|sw_register\.js|flutter_bootstrap\.js|version\.json)$ {
        add_header Cache-Control "no-cache, no-store, must-revalidate" always;
        try_files $uri =404;
    }

    location / {
        try_files $uri /index.html;
    }
}
```

### Cloudflare Pages / Static Host `_headers` Reference
```text
/*
  Content-Security-Policy: default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data:; worker-src 'self' blob:; connect-src 'self' blob: data:; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none';
  X-Frame-Options: DENY
  X-Content-Type-Options: nosniff
  Strict-Transport-Security: max-age=31536000; includeSubDomains
  Referrer-Policy: no-referrer
  Permissions-Policy: camera=(), microphone=(), geolocation=(), payment=(), usb=()

/offline_sw.js
  Cache-Control: no-cache, no-store, must-revalidate

/index.html
  Cache-Control: no-cache, no-store, must-revalidate
```

---

## 3. External AI Endpoints (Same-Origin Policy Preservation)

By default, `connect-src 'self' blob: data:` **blocks cross-origin AI requests** from the browser. Do **not** weaken `connect-src` to `https:` or `*` globally. If a deployer explicitly chooses to support optional Web AI inference, use either:
1. A **same-origin reverse proxy** path (e.g., `/api/llm/v1/...` on the same origin, which keeps `connect-src 'self'` intact); OR
2. An explicit narrow origin allowlist configured strictly by the hosting operator for an authorized self-hosted endpoint, preserving explicit in-app per-request consent and `AiSessionKeyVault` RAM-only secrets.

---

## 4. Known Browser Limitations & Rollback

- **Web Attachments:** Browser builds persist attachment metadata only (`WebAttachmentStorageStub`); binary file bytes remain desktop-only and must not be represented as persisted on Web.
- **Database Snapshots & OS Notifications:** Raw SQLite `VACUUM INTO` file snapshots and OS-level desktop notifications are desktop-only; Web users export `.altbak`/`.altbak.enc` via `WebBackupFileAdapter` and receive in-app fallback reminders.
- **Volatile Storage Guard:** If a browser context blocks OPFS (`wasm:inMemory`), the **Non-Durable Storage Warning** banner activates with direct **Export Recovery** navigation.
- **Rollback Procedure:** Redeploy the prior verified Web ZIP build (`dist/phase14_archive/...` or tagged CI artifact), ensure `/offline_sw.js` serves with `no-cache`, and verify `navigator.serviceWorker.getRegistrations()` updates `CACHE_VERSION` cleanly.

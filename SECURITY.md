# Security Policy

## Architecture & Threat Model

CallRelay is designed with minimal attack surface, strict privacy defaults, and fail-closed transport security:

- **Fail-Closed Configuration:** There is no hardcoded default or fallback topic. If `/var/mobile/Library/Preferences/com.callrelay.topic.txt` is missing, unreadable, or invalid, no network request is sent.
- **HTTPS-Only Transport:** Only `https://` URLs with a non-empty host are accepted. Plain `http://` URLs are rejected. TLS verification is never bypassed; iOS 12 includes `ISRG Root X1` natively in its system trust store.
- **High-Entropy Topics & Optional Auth:** The built-in generator creates 128-bit CSPRNG topics via `arc4random_buf`. Optional `Authorization: Bearer <token>` authentication is supported for private/self-hosted `ntfy` servers.
- **Strict File Permissions:** Topic URL, preferences (including optional Bearer token), status file, and optional debug log are written with `chmod 0600` (owner-only read/write).
- **Zero-NAND & Memory Hygiene:**
  - `debugLog` is **disabled by default**. On normal calls, caller names and phone numbers are never written to disk.
  - Ephemeral `NSURLSession` instances disable `URLCache`, `HTTPCookieStorage`, and `URLCredentialStorage`, and call `finishTasksAndInvalidate` immediately in the completion handler.
  - The in-memory dedup set (`gSentCalls`) is lazily allocated and automatically purged 30 seconds after the last call.
  - Even when optional logging is enabled, logs cap at 60 lines and never record the secret topic path, Bearer token, or caller name/number.

## Supported Versions

| Version | Supported |
|---|---|
| `1.0.x` | Yes |

## Reporting a Vulnerability

Please report security vulnerabilities privately via GitHub Security Advisories or by emailing **efe@efedemir.me** (do not open a public issue with exploit details). Include reproduction steps and the affected iOS 12 jailbreak environment.

# Security Policy

## Reporting a Vulnerability

Please report vulnerabilities privately through
[GitHub Security Advisories](https://github.com/reverendomm/LocalizeIt/security/advisories/new).
Do not open a public issue for an unpatched vulnerability.

## Credential Handling

Never commit App Store Connect credentials, private `.p8` keys, or generated
JWTs.
App Store Connect credentials are persisted locally in macOS Keychain.

## Model Files

The translation model is downloaded separately and must not be committed to
this repository.

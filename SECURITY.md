# Security

## Reporting a vulnerability

Please report security problems privately through
[GitHub's private vulnerability reporting](https://github.com/stephen198400/OhMyBrowser/security/advisories/new),
not in a public issue. Include the OhMyBrowser version (OhMyBrowser ▸ About OhMyBrowser), your macOS version, and
the steps or a page that shows the problem.

OhMyBrowser is made by one person, so there is no guaranteed turnaround, but reports are read
within a few days and fixes ship as a signed update that installs on its own. Reporters
are credited in the release notes unless they'd rather not be.

## Supported versions

Only the latest release is supported. OhMyBrowser updates itself from this fork's own feed, and fixes are not backported.

## Scope

In scope: anything OhMyBrowser adds on top of Chromium, for example

- the `from://` scheme and what pages or other apps can reach through it
- import from other browsers, and the passwords and cookies it moves
- the update feed and signature checks (Sparkle)
- extensions, native messaging hosts and the Chrome Web Store install flow
- OhMyBrowser's layer and patches in the engine (`engine/chromium`) and the switches OhMyBrowser starts Chromium with
- passkeys, Safe Storage and other Keychain use

Out of scope: bugs in Chromium itself, which belong with the
[Chromium project](https://www.chromium.org/Home/chromium-security/reporting-security-bugs/).
If OhMyBrowser ships a Chromium version with a known, fixed vulnerability for longer than a few
days, that is worth an ordinary issue.

Known gaps: OhMyBrowser has
no Google Safe Browsing, so there are no warnings for known phishing or malware pages.

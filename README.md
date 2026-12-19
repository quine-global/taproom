# Homebrew Explorer

A Flutter desktop frontend for Homebrew: browse what's installed, see and
apply upgrades, search formulae and casks, and explore your taps.

It drives the `brew` CLI directly (JSON output for queries, streamed output
for installs), so it needs Homebrew at `/opt/homebrew` or `/usr/local` and
runs **without the macOS App Sandbox** (see `macos/Runner/*.entitlements`),
since a sandboxed app can't launch `brew`.

Casks whose installers need `sudo` prompt for your password via a native
dialog (a `SUDO_ASKPASS` helper written to the temp dir at launch).

Homebrew loads nothing from a third-party tap until you trust it (`brew
trust`). The Taps page marks taps that aren't trusted and can trust or stop
trusting them, and Add tap trusts the new tap unless you untick it. A
package from an untrusted tap shows "not trusted", with a button to trust
just that package. When Homebrew refuses an install, upgrade or lookup for
this reason, the app asks whether to trust the package or its whole tap,
then tries again.

## Develop

Tasks are defined in `Taskfile.yml` ([go-task](https://taskfile.dev),
`brew install go-task`); run `task` to list them. Without Flutter on your
PATH they take it from the Nix flake's dev shell (`flake.nix`; the first
run downloads it); `task shell` opens that shell.

    task run     # debug build; needs full Xcode, not just the Command Line Tools
    task check   # format check + analyze + tests (tests include read-only
                 # checks against your real brew)
    task install # release build copied to /Applications

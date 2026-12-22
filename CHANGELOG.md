# Changelog

## Unreleased

## 0.1.2 - 2026-12-22

**Highlights:** Asking for help with `--help` or `-h` no longer risks changing the whitelist or requesting Reminders access.

- Show subcommand help without contacting the app and reject incomplete, conflicting, or unknown CLI options before reading or changing anything.

## 0.1.1 - 2026-12-21

**Highlights:** The menu bar app stays running when a bridge client disconnects, and the CLI catches invalid audit limits before connecting.

- Keep the menu bar app running when a bridge client disconnects, and return a normal CLI error if the app disconnects during a write. Thanks @SebTardif.
- Reject missing or nonnumeric `audit list --limit` values with exit status 2.
- Move CI and signed release verification to Xcode 27 runners, preserving macOS 14 and verifying Intel CLI execution under Rosetta; add non-publishing release dry runs.

## 0.1.0 - 2026-09-14

**Highlights:** Timed-out commands now stop surviving child processes, and Reminders permission requests build correctly with older EventKit SDK annotations.

- Add signed and notarized universal macOS downloads and a `fluegel --version` command.
- Fix timed-out commands leaving child processes running when their parent exits on SIGTERM.
- Fix Swift 6 builds with older EventKit SDK annotations by keeping Reminders permission requests on the main actor.

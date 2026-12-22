# CLI reference

The `fluegel` CLI talks to the Fluegel menu bar app over its local bridge. Start the app in the logged-in GUI session before using commands other than `--help` and `--version`.

## Commands

```text
fluegel --version
fluegel status
fluegel run -- /full/path [args...]
fluegel allow list
fluegel allow add --path /full/path --permission reminders [--name name]
fluegel allow remove --path /full/path
fluegel permissions status reminders
fluegel permissions request reminders
fluegel audit list [--limit n]
```

`fluegel help`, `fluegel --help`, and `fluegel -h` print this command list. Every subcommand accepts `--help` or `-h` and exits successfully without contacting the app. In `run`, help flags after the executable go to the child.

Supply a nonblank value for every option. Use `--path`, `--name`, and `--limit` at most once per command. Omit `--name` to use the executable's filename. Each `--permission` must name a supported permission. Unexpected arguments and invalid values exit with status 2 before connecting.

`fluegel --version` prints the release version without connecting to the app.

## Status

```bash
fluegel status
```

The command prints `ok` followed by the number of whitelist entries when the bridge is reachable and the local token is accepted. If a client disconnects while the app is replying, the bridge continues to serve subsequent requests. A broken connection during a CLI write exits with status 1.

## Run

```bash
fluegel run -- /full/path [args...]
```

The executable path must be absolute and match an enabled whitelist entry exactly. Arguments after the executable are passed through unchanged. The child process inherits Fluegel's environment, uses the CLI's current directory, and has a 30-second default timeout.

On timeout, Fluegel sends SIGTERM to the command's process group, waits up to two seconds for the parent to exit, then sends SIGKILL to any remaining group members. Children that ignore SIGTERM are also stopped when their parent exits first.

The separator is optional, but it makes the boundary between Fluegel's arguments and the child command clear.

## Whitelist

```bash
fluegel allow list
fluegel allow add --path /full/path --permission reminders [--name name]
fluegel allow remove --path /full/path
```

Adding an existing path updates its entry. The app requires local device-owner authentication before adding, updating, or removing an entry. Reminders is currently the only accepted permission name.

## Permissions

```bash
fluegel permissions status reminders
fluegel permissions request reminders
```

`status` prints the current EventKit authorization state. `request` asks macOS for full Reminders access and may display a system prompt.

## Audit

```bash
fluegel audit list
fluegel audit list --limit 10
```

The command prints recent decisions newest first. Each line includes the timestamp, decision, executable path, and reason. Omitting `--limit` returns up to 20 entries. If you supply the flag, give it a positive integer. Missing, nonnumeric and nonpositive values exit with status 2 before connecting.

## Exit behavior

- `0` means the requested bridge operation succeeded.
- `1` means the app rejected the operation or the bridge failed. `run` instead returns the child command's exit code when the child starts.
- `2` means the CLI arguments were invalid.

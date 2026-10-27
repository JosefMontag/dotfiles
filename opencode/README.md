# OpenCode session sync

Each machine keeps its own OpenCode database. A background job copies session
transcripts into Google Drive as ordinary JSON files, and pulls newer
transcripts in from the other machines. The session ID does not change, so
you search for the session you left in the office and continue it. You do
not close OpenCode, and you do not set `OPENCODE_DB`.

A finished turn is published within about a minute, and again on shutdown.
Insync then uploads the file. Five minutes is the normal wait, not a step
you have to remember.

This does not sync undo snapshots. The paper files themselves still come
across through Drive. API keys stay in each machine's own database. The
transcripts can contain whatever was said in the session, and they sit in
your Drive folder.

## Install on another machine

Upgrade OpenCode first, so both machines speak the same transcript format:

```sh
opencode upgrade
cd ~/dotfiles
git pull
./opencode/install.sh
```

Quit OpenCode once after the first install on a machine that was using the
shared `opencode.db`, then open it again. The installer moves that database
back to the normal local path and turns the shared-file setting off. Check
with:

```sh
opencode debug paths db
opencode-session-sync --status
```

The database path should be `~/.local/share/opencode/opencode.db`, not the
Drive folder.

## If you left a window open

Leaving an OpenCode window open does not block the sync. Do not type into
that old window after you have continued the same session on another
machine. Close it and open the session again, so you get the continuation
rather than the stale view.

## Layout

```text
~/dotfiles/opencode/                         this package
~/.local/bin/opencode-session-sync           installed command
~/.config/systemd/user/opencode-session-sync.service
/home/jm/GD/4SYNCFILES/opencode/sessions/<hostname>/*.json
```

Override the Drive path on a machine where it differs:

```sh
OPENCODE_SESSION_SYNC_DIR=/some/other/sessions
OPENCODE_SESSION_SYNC_BRIDGE_DB=/some/other/opencode.db
```

`opencode.db` next to the `sessions` folder is the old shared-database
method. Do not point `OPENCODE_DB` at it. After every machine has run
`install.sh`, nothing writes that file anymore.

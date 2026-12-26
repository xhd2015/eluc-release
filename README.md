# eluc

**eluc** is an Agent Orchestrator: a local console that runs, watches and steers
many coding-agent sessions at once. Sessions are grouped under topics on one
board, work that waits lives in a TODO queue, and each session opens a
conversation you can read, answer and preview files in — from a laptop or a
phone.

<img src="docs/images/landing.png" alt="Landing: ask anything in the composer, or open the board" width="390">

## Features

- **Multiple agent runners** — one installation drives several agent runners,
  each with its own models, reasoning effort and credentials: `dsh-go`, `dsh`,
  `codex` and `claude-code` ship as runner rows you can enable, disable or point
  at another home.
  The model list is the runner's own, so picking a model picks the runner that
  can run it. New Agent, the home page chat and the quick chat all start from the
  same remembered runner and model.
- **Servers** — one installation sees every eluc server this machine knows. The
  header switcher and its Servers page show each server's CPU, memory, swap and
  disk, the apps running on it with Start / Close / Quit, and its process table;
  switching moves the page to another server without losing your place.
- **Slack notifications** — let eluc post to Slack when a session finishes,
  waits for you, errors or is aborted (`eluc server --enable-slack-notification`,
  webhook and channel in Settings › Slack).
- **Topic board** — every session grouped under a topic, with counts for
  Running / Finished / Idle, a bulk menu per chip, and a preview that opens over
  the board without losing your place.
- **TODO queue on each topic** — add, edit, reorder, pin, attach and **send** a
  TODO to an agent, either into a running session or to a brand-new one, with
  the TODO text staged in that session's composer.
- **Git status board** — the projects list opens a board of the selected
  repositories: their main checkout state and worktree count, the recent commits
  and tags aligned by full SHA, a Fetch & Rebase & Sync on each cell, extra
  servers to compare against, and repositories discovered by scanning a
  directory.
- **Session previews** — transcript with tool calls and images, questions and
  approval cards, a file preview with download, a terminal and a command runner
  bound to the same checkout.
- **Side chat** — a session can open a side conversation answered by the same
  runner in the same workspace, inheriting the thread so far while the original
  session stays usable.
- **Mobile first** — every page works at 390px: drawers instead of sidebars,
  sheets instead of hover menus, touch-sized controls.

## Orchestrator, in four steps

1. **Add a topic.** The board groups sessions under topics you name.

   <img src="docs/images/orchestrator-topic.png" alt="Orchestrator board: the new Release notes topic card, inside it the empty THREADS and QUEUE sections" width="390">

2. **Add a TODO to its queue.** The TODO belongs to a project; the queue lists
   what is still open, what was created and what is done.

   <img src="docs/images/orchestrator-todo.png" alt="Orchestrator board: the TODO listed in the Release notes queue, tagged with its project" width="390">

3. **Send the TODO to a New Agent.** The send sheet names the TODO, the agent
   runner that will run it and the working directory it starts in; **Create and
   send** opens the session with the TODO text already in its composer.

   <img src="docs/images/orchestrator-send.png" alt="Send sheet: New Agent for the TODO, with the Agent runner and Project directory fields and Create and send" width="390">

4. **The agent finishes.** Its session settles into **Finished** — the chips read
   Finished · 1 and Running · 0 — and the topic card shows the session it ran and
   the TODO it came from.

   <img src="docs/images/orchestrator-finished.png" alt="Orchestrator board: chips Finished · 1 and Running · 0, the Release notes topic card holding the finished session">
   <img src="docs/images/orchestrator-finished-mobile.png" alt="The same finished board on a phone" width="390">

## Installation

```sh
curl -fsSL https://raw.githubusercontent.com/xhd2015/eluc-release/master/install.sh | bash
```

Pin a version:

```sh
INSTALL_TAG=v0.0.21 bash install.sh
```

Supported platforms: macOS and Linux, `amd64` and `arm64`.

The script installs `eluc` into `~/.local/bin` and adds `~/.local/bin` to your
shell profile when it is not on `PATH` yet. Run it again and it compares the
installed release with the latest one: when the version is the same and the
SHA-256 matches the release's `SHA256SUMS`, nothing is downloaded.

Then start it:

```sh
eluc server
```

Open the URL it prints (`http://localhost:8422` by default).

## License

MIT — see [LICENSE](LICENSE).

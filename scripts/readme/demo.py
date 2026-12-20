#!/usr/bin/env python3
"""Makes the repositories and the app data for the screenshots in the README. All content is invented.

    scripts/readme/demo.py <folder>     # replaces the folder
"""
import json
import os
import shutil
import subprocess
import sys
import time
import uuid
from pathlib import Path

base = Path(sys.argv[1]).resolve()
shutil.rmtree(base, ignore_errors=True)
support, harbor, lighthouse = base / "support", base / "harbor", base / "lighthouse"
tree = base / "trees" / "offline-queue"


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def git(root, *arguments, author="Ada Byron", date=None):
    # Nothing of the user's git setup gets into the demo.
    environment = {
        "PATH": os.environ["PATH"], "HOME": str(base), "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_AUTHOR_NAME": author, "GIT_AUTHOR_EMAIL": "demo@example.com",
        "GIT_COMMITTER_NAME": author, "GIT_COMMITTER_EMAIL": "demo@example.com",
    }
    if date:
        environment["GIT_AUTHOR_DATE"] = environment["GIT_COMMITTER_DATE"] = date
    subprocess.run(["git", *arguments], cwd=root, env=environment, check=True, stdout=subprocess.DEVNULL)


def commit(root, message, author, days, clock):
    date = time.strftime("%Y-%m-%d", time.localtime(time.time() - days * 86400)) + f"T{clock}:00"
    git(root, "add", "-A")
    git(root, "commit", "-q", "-m", message, author=author, date=date)


HEADER = """<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="300" viewBox="0 0 1200 300">
<defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#12343A"/>
<stop offset="0.6" stop-color="#1E6E78"/><stop offset="1" stop-color="#F2B36B"/></linearGradient></defs>
<rect width="1200" height="300" rx="18" fill="url(#s)"/><circle cx="930" cy="205" r="46" fill="#FFE2B0"/>
<path d="M0 225 Q150 195 300 225 T600 225 T900 225 T1200 225 V282 Q1200 300 1182 300 H18 Q0 300 0 282Z" fill="#0C2327"/>
<path d="M0 248 Q150 220 300 248 T600 248 T900 248 T1200 248 V282 Q1200 300 1182 300 H18 Q0 300 0 282Z" fill="#123C44"/>
<path d="M745 212 l70 0 l-12 22 l-46 0z M778 208 V150 L812 204z" fill="#F4EDE0"/>
<text x="80" y="135" font-family="Helvetica Neue, Helvetica" font-size="72" font-weight="700" fill="#FFFFFF">Harbor</text>
<text x="83" y="178" font-family="Helvetica Neue, Helvetica" font-size="26" fill="#CFE6E8">A small queue for jobs that must arrive.</text>
</svg>
"""

README = """<p align="center">
  <img src="docs/header.svg" width="100%" alt="Harbor">
</p>

<p align="center">
  <a href="docs/start.md">Get started</a> · <a href="specs/architecture.md">Architecture</a> · <a href="specs/delivery.md">Delivery</a><br>
  Runs on <b>macOS</b> and <b>Linux</b>. Press <kbd>⌃C</kbd> to stop it.
</p>

## What it does

Harbor keeps jobs on disk until a worker confirms them. It needs no server and no database.

<table>
  <tr><th>Part</th><th>Job</th></tr>
  <tr><td><code>harbor add</code></td><td>Puts a job into the queue</td></tr>
  <tr><td><code>harbor work</code></td><td>Runs the jobs, one after the other</td></tr>
</table>

## Why

A job that gets lost is worse than a job that runs twice.
"""

ARCHITECTURE = """# Architecture

Harbor has three parts. Each part does one thing, and all of them share one folder.

```mermaid
flowchart LR
    App["App"] -->|adds a job| Queue[("Queue on disk")]
    Queue --> Worker["Worker"]
    Worker -->|confirms| Queue
    Worker -->|three failures| Shelf["Shelf"]
    Shelf -->|try again| Queue
    Worker --> Log["Log"]
```

## The queue

- [x] One file for each job, with the time in its name
- [x] A job stays until a worker confirms it
- [ ] Jobs with a priority

> A job can run twice. Each worker must allow that.

## The worker

The worker reads the oldest job first. See [delivery](delivery.md) for the rules.

```swift
func next() throws -> Job? {
    try folder.jobs.min { $0.date < $1.date }
}
```
"""

DELIVERY_1 = """# Delivery

A worker takes the oldest job. It has ten minutes to confirm the job.

## Retries

| Attempt | Wait |
|---|---|
| 1 | none |
| 2 | 1 minute |

## Rules

- A job runs at least once.
- The worker writes each attempt to the log.
- A job without an answer counts as failed.

The order of the jobs is not guaranteed.
"""
DELIVERY_2 = DELIVERY_1.replace("| 2 | 1 minute |", "| 2 | 1 minute |\n| 3 | 10 minutes |")
DELIVERY_3 = DELIVERY_2 + """
## The shelf

After the last attempt, the job goes to the shelf. Nobody deletes it.

## Questions

Who looks at the shelf each morning?
"""
DELIVERY_NOW = (
    DELIVERY_3.replace("It has ten minutes to confirm the job.", "It has **five minutes** to confirm the job.")
    .replace("| 3 | 10 minutes |", "| 3 | 15 minutes |\n| 4 | 1 hour |")
    .replace("- The worker writes each attempt to the log.\n", "")
    .replace("- A job without an answer counts as failed.",
             "- A job without an answer counts as failed, not as lost.\n- A failed job keeps its place in the log.")
    .replace("Nobody deletes it.", "Nobody deletes it, and the app shows a note.")
)

write(harbor / "README.md", README)
write(harbor / "docs/header.svg", HEADER)
write(harbor / "docs/start.md", "# Get started\n\nInstall Harbor, then add your first job.\n")
write(harbor / "AGENTS.md", "# AGENTS.md\n\nRead `specs/` first. Keep each change small.\n")
write(harbor / ".claude/skills/release/SKILL.md", "---\nname: release\ndescription: Makes a release.\n---\n\n# Release\n")
write(harbor / "specs/architecture.md", ARCHITECTURE)
write(harbor / "specs/delivery.md", DELIVERY_1)
write(harbor / "specs/roadmap.md", "# Roadmap\n\n- [x] Queue on disk\n- [ ] Priorities\n")
git(harbor, "init", "-q", "-b", "main")
commit(harbor, "Describe the queue and the delivery", "Alan Turing", 9, "09:12")
write(harbor / "specs/delivery.md", DELIVERY_2)
commit(harbor, "Try a job three times", "Grace Hopper", 4, "14:40")
write(harbor / "specs/delivery.md", DELIVERY_3)
commit(harbor, "Put failed jobs on a shelf", "Ada Byron", 1, "16:05")
git(harbor, "remote", "add", "origin", "https://github.com/example/harbor.git")
# The last commit is not pushed.
git(harbor, "update-ref", "refs/remotes/origin/main", "HEAD~1")
git(harbor, "branch", "-q", "--set-upstream-to=origin/main", "main")
git(harbor, "worktree", "add", "-q", "--no-track", "-b", "offline-queue", str(tree), "origin/main")
write(tree / "docs/start.md", "# Get started\n\nInstall Harbor, then add your first job. You need no network.\n")
commit(tree, "Say that the first job needs no network", "Ada Byron", 1, "17:10")
write(tree / "AGENTS.md", "# AGENTS.md\n\nRead `specs/` first. Keep each change small.\n\nHarbor must work offline.\n")
commit(tree, "Add the offline rule for agents", "Ada Byron", 1, "17:25")
write(tree / "specs/offline.md", "# Offline\n\nHarbor works without a network.\n")
write(harbor / "specs/delivery.md", DELIVERY_NOW)

write(lighthouse / "README.md", "# Lighthouse\n\nShows the state of all queues.\n")
write(lighthouse / "specs/dashboard.md", "# Dashboard\n\nOne page, no settings.\n")
git(lighthouse, "init", "-q", "-b", "main")
commit(lighthouse, "Start", "Grace Hopper", 20, "10:00")
git(lighthouse, "remote", "add", "origin", "https://github.com/example/lighthouse.git")
# Two commits are on the server only.
for number, subject in enumerate(["Add a filter", "Show the oldest job"]):
    write(lighthouse / "specs/dashboard.md", f"# Dashboard\n\nOne page, no settings. {number}\n")
    commit(lighthouse, subject, "Alan Turing", 1, f"1{number}:30")
git(lighthouse, "update-ref", "refs/remotes/origin/main", "HEAD")
git(lighthouse, "reset", "-q", "--hard", "HEAD~2")
git(lighthouse, "branch", "-q", "--set-upstream-to=origin/main", "main")
# The last look at the server was four minutes ago.
for repository in [harbor, lighthouse]:
    look = repository / ".git/FETCH_HEAD"
    look.write_text("demo\n")
    os.utime(look, (time.time() - 240, time.time() - 240))

# The data of the app.
ids = {name: str(uuid.uuid5(uuid.NAMESPACE_URL, name)).upper() for name in ["harbor", "lighthouse", "ask", "order"]}


def message(role, task, text, changes=()):
    name = "order" if task == "order" and role == "claude" else f"{role}-{task}"
    return {
        "id": str(uuid.uuid5(uuid.NAMESPACE_URL, name)).upper(), "role": role, "task": task, "text": text,
        "root": harbor.as_uri() + "/", "changes": list(changes), "isUndone": False, "keptPaths": [],
    }


order = message(
    "claude", "order",
    "The worker now has **five minutes**, and there is a fourth attempt after one hour. "
    "I also said what happens to a job without an answer.",
    [{"path": "specs/delivery.md", "isNew": False, "digest": ""}])
chat = {
    "sessions": {},
    "messages": [
        message("user", "question", "What happens to a job after the last attempt?"),
        message(
            "claude", "question",
            "It goes to the **shelf** and stays there. See [delivery.md](specs/delivery.md).\n\n"
            "- Nobody deletes it.\n- A person can put it back into the queue."),
        message("user", "order", "Give the worker five minutes, and add a fourth attempt."),
        order,
    ],
}
write(support / "chats.json", json.dumps({"chats": {str(harbor): chat}, "marked": {str(harbor): ["specs/delivery.md"]}}))
write(support / "orders" / order["id"] / "specs/delivery.md", DELIVERY_3)
rows = [f"folder:{ids['harbor']}", f"worktree:{harbor}", f"worktree:{tree}", f"path:{harbor}/specs",
        f"path:{tree}/specs", f"folder:{ids['lighthouse']}", f"path:{lighthouse}/specs"]
write(support / "library.json", json.dumps({
    "folders": [{"id": ids["harbor"], "url": harbor.as_uri() + "/"}, {"id": ids["lighthouse"], "url": lighthouse.as_uri() + "/"}],
    "expanded": rows, "sortsByName": True}))
now = time.time() - 978307200
window = lambda used, hours: {"utilization": used, "resetsAt": now + hours * 3600, "isBlocked": False}
write(support / "usage.json", json.dumps({
    "updatedAt": now, "fiveHour": window(0.28, 3), "week": window(0.41, 80), "fable": window(0.62, 80)}))

# A shell without the user's setup, for the picture of the terminal.
shell = base / "shell"
write(shell, f"""#!/bin/bash
export HOME="{base}" GIT_CONFIG_NOSYSTEM=1 PS1='harbor $ ' BASH_SILENCE_DEPRECATION_WARNING=1
echo 'harbor $ git status --short'; git status --short
echo 'harbor $ grep -n shelf specs/*.md'; grep -n shelf specs/*.md
exec /bin/bash --noprofile --norc -i
""")
shell.chmod(0o755)

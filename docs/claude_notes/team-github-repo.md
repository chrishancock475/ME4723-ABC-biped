---
name: team-github-repo
description: Project is in the private GitHub repo chrishancock475/ABC-biped (2026-11-23), with CLAUDE.md, notes copy and chat history for teammates
metadata:
  type: project
---

On 2026-11-23 the whole project folder was put in git and pushed to the PRIVATE repo https://github.com/chrishancock475/ABC-biped (branch main) so teammates can edit firmware/hardware and ask their own Claude about it.

- Commit 1: everything except GIFs. Commit 2: 522 sim GIFs (~2.2 GB) in Git LFS (user chose LFS).
- Repo commits use the GitHub no-reply email (local git config); the user's global git email is their Gmail, which must stay private.
- Context for teammates: CLAUDE.md (root guide), README.md, docs/claude_notes/ (copies of these memory files: re-copy after updating memory), docs/chat_history/*.md made by docs/chat_history/export_chats.py (user + Claude text only, emails stripped; rerun to refresh).
- .gitignore leaves out app/test telemetry logs, build outputs and share zips.

- 2026-11-24: the local repo MOVED to C:\Users\drago\Documents\GitHub\ABC-biped (user asked; robocopy copy, git verified; hard-coded paths in designs/CN scripts updated). The old folder C:\Users\drago\Documents\ME4723 Biped Analysis is a stale copy until deleted - work only in the new one.

**Why:** the team works from one shared repo now; the local folder is the git working copy.
**How to apply:** commit and push new work there when the user asks; keep docs/claude_notes and chat exports refreshed. Related: [[abc-biped-cad-state]]

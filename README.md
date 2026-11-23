# Team ABC biped (ME 4723 capstone)

A 4-DOF educational walking robot based on the Arduino Engineering Kit Rev 2. A Nano 33 IoT and a Nano Motor Carrier drive four micro servos, an 18650 cell hangs under the chassis, and a MATLAB app controls it over Bluetooth.

## What's here

| Folder | Contents |
|---|---|
| `firmware/` | Robot firmware: `biped_walker` (main, LQR balance), the PID variant, and the custom Motor Carrier firmware |
| `pc_controller/` | MATLAB control app. Start with `TEAMMATE_GUIDE.md` |
| `analysis/` | MATLAB design analysis and physics simulation; `analysis/cad/` holds the SolidWorks build scripts and parts (`new_parts/`) |
| `STL for printing/` | Current print files, named by part number and rev |
| `designs/CN/` | Analysis of Chijindum's alternative design |
| `docs/` | Project notes and the full Claude chat history (see below) |

## Getting started

1. **Clone:** install [Git LFS](https://git-lfs.com) first. The simulation GIFs (~2.2 GB) are stored there. To skip them, clone with `GIT_LFS_SKIP_SMUDGE=1`.
2. **Drive the robot:** read `pc_controller/TEAMMATE_GUIDE.md`.
3. **Edit firmware:** read `firmware/biped_walker/README.md`.
4. **Change a part:** read `analysis/cad/PART_REGISTER.md`. Every printed part has an engraved number and rev.

## Asking Claude about the project

Open this folder in Claude Code (or upload it to a Claude project). `CLAUDE.md` tells Claude where everything is.

The reasoning behind the design is in:
- `docs/claude_notes/`: running design notes;
- `docs/chat_history/`: the original build conversations, as readable Markdown.

So you can ask things like "why is the battery 70 mm below the hip?" or "what does `k_set` do?" and get the recorded answer.

`docs/chat_history/export_chats.py` regenerates the chat Markdown from Claude Code transcripts. It strips tool output and e-mail addresses.

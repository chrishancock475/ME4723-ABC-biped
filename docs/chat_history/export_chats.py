"""export_chats.py - turn Claude Code session transcripts (.jsonl) into readable Markdown for the team repo.

Keeps: the user's messages (including ones sent mid-turn), Claude's replies, and a one-line note for each tool call.
Drops: system reminders, tool output, screenshots, thinking, bookkeeping records, side-agent (sidechain) traffic.
Redacts: e-mail addresses (except none are kept) and access tokens.

Usage:  python -I export_chats.py <out_dir> <session.jsonl> [<session.jsonl> ...]
"""
import json, os, re, sys
from datetime import datetime

EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")
TOKEN = re.compile(r"\b(gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9_-]{20,})\b")
TAGS = re.compile(r"<(system-reminder|task-notification|local-command-stdout|command-message|command-args|"
                  r"artifact-view-context|artifact-content-authored-by-others|side-sessions-event)[^>]*>.*?</\1>|"
                  r"<artifact-content-authored-by-others/>", re.S)
MIDTURN = re.compile(r"The user sent a new message while you were working:\s*\n(.*?)(?:\n\s*\nThis is how Claude Code surfaces|\Z)", re.S)


def clean(t):
    t = TAGS.sub("", t)
    t = EMAIL.sub("[email removed]", t)
    t = TOKEN.sub("[token removed]", t)
    return t.strip()


def blocks(content):
    if isinstance(content, str):
        return [{"type": "text", "text": content}]
    return content or []


def tool_line(b):
    inp = b.get("input") or {}
    desc = inp.get("description") or inp.get("action_summary") or inp.get("file_path") or inp.get("pattern") or inp.get("skill") or ""
    if not desc and isinstance(inp.get("command"), str):
        desc = inp["command"].splitlines()[0][:100]
    return f"> *[{b.get('name', 'tool')}] {clean(str(desc))[:160]}*"


def export(path, out_dir):
    title, recs = None, []
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            try:
                d = json.loads(line)
            except ValueError:
                continue
            if d.get("type") == "custom-title":
                title = d.get("customTitle") or title
            if d.get("type") in ("user", "assistant") and not d.get("isSidechain"):
                recs.append(d)
    out, last_role, first_ts = [], None, None
    for d in recs:
        ts = d.get("timestamp", "")
        first_ts = first_ts or ts
        msg = d.get("message") or {}
        if d["type"] == "user":
            if d.get("isMeta") or d.get("turnOrigin") in ("task_notification", "peer") or d.get("promptSource") == "system":
                continue   # skill bodies, background-task and system notes: not typed by the user
            has_result = any(b.get("type") == "tool_result" for b in blocks(msg.get("content")))
            typed = d.get("turnOrigin") in ("human", "sdk") or d.get("isCompactSummary") or (d.get("turnOrigin") is None and not has_result)
            texts = []
            for b in blocks(msg.get("content")):
                if b.get("type") == "text" and typed:
                    t = clean(b.get("text", ""))
                    if d.get("isCompactSummary"):
                        t = "*(context summary written when the conversation was compacted)*\n\n" + t
                    if t:
                        texts.append(t)
                elif b.get("type") == "tool_result":
                    c = b.get("content")
                    raw = c if isinstance(c, str) else " ".join(x.get("text", "") for x in (c or []) if isinstance(x, dict))
                    for m in MIDTURN.finditer(raw):
                        texts.append(clean(m.group(1)))
            if texts:
                out.append(f"\n### User  <sub>{ts[:16].replace('T', ' ')}</sub>\n\n" + "\n\n".join(texts))
                last_role = "user"
        else:
            parts = []
            for b in blocks(msg.get("content")):
                if b.get("type") == "text" and clean(b.get("text", "")):
                    parts.append(clean(b["text"]))
                elif b.get("type") == "tool_use":
                    parts.append(tool_line(b))
            if parts:
                if last_role != "assistant":
                    out.append("\n### Claude\n")
                out.append("\n\n".join(parts))
                last_role = "assistant"
    if not out:
        return None
    sid = os.path.splitext(os.path.basename(path))[0]
    day = first_ts[:10] if first_ts else "undated"
    name = re.sub(r"[^A-Za-z0-9]+", "_", title or sid[:8]).strip("_")[:60]
    fn = os.path.join(out_dir, f"{day}_{name}.md")
    with open(fn, "w", encoding="utf-8") as f:
        f.write(f"# Chat: {title or sid}\n\nSession {sid}, started {first_ts[:16].replace('T', ' ')} UTC. "
                "Exported by export_chats.py: user messages and Claude's replies only; tool calls are one-line notes, "
                "tool output and system text are left out, e-mail addresses removed.\n")
        f.write("\n".join(out) + "\n")
    return fn, len(out)


if __name__ == "__main__":
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)
    for p in sys.argv[2:]:
        r = export(p, out_dir)
        print(p, "->", r)

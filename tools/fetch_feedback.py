"""Pull the players' notes (Config.Feedback, FeedbackService) from the live game's data store.

    python tools/fetch_feedback.py

Reads every entry of the PlayerNotes_v1 standard data store (the friends playtest wrote to
TesterFeedback_v1) through Open Cloud and writes
  work/feedback/player_notes.json  every note, oldest first (kept between runs; only new keys are fetched)
  work/feedback/PLAYER_NOTES.md the notes grouped by kind, newest first, with where each player stood
work/ is git-ignored: the notes are players' own words.

Needs ROBLOX_API_KEY in the environment, an Open Cloud key with Data Stores read access
("universe-datastores.objects:list" and ":read") for the Seal a Curse experience. The key is
never printed. Standard library only.
"""

import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

UNIVERSE_ID = "10781656581"
STORE = "PlayerNotes_v1"
BASE = f"https://apis.roblox.com/datastores/v1/universes/{UNIVERSE_ID}/standard-datastores/datastore/entries"
OUT = Path(__file__).resolve().parent.parent / "work" / "feedback"
ORDER = ["Bug", "Confusing", "Idea", "Fun", "Other"]


def request(url: str, key: str):
    req = urllib.request.Request(url, headers={"x-api-key": key, "User-Agent": "seal-a-curse-tools"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=30) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as err:
            if err.code == 429 and attempt < 3:
                time.sleep(2 + attempt * 2)
                continue
            if err.code in (401, 403):
                sys.exit(
                    f"Open Cloud refused the request ({err.code}). The API key needs Data Stores "
                    "read + list access for the Seal a Curse experience (Creator Hub > Open Cloud > "
                    "API Keys > edit the key > add 'universe-datastores.objects' list and read)."
                )
            raise
    raise RuntimeError("rate limited")


def list_keys(key: str) -> list[str]:
    keys, cursor = [], ""
    while True:
        query = {"datastoreName": STORE, "limit": "100"}
        if cursor:
            query["cursor"] = cursor
        page = request(f"{BASE}?{urllib.parse.urlencode(query)}", key)
        keys += [entry["key"] for entry in page.get("keys", [])]
        cursor = page.get("nextPageCursor") or ""
        if not cursor:
            return keys


def get_entry(entry_key: str, key: str):
    query = urllib.parse.urlencode({"datastoreName": STORE, "entryKey": entry_key})
    return request(f"{BASE}/entry?{query}", key)


def describe(note: dict) -> str:
    ctx, device = note.get("Context") or {}, note.get("Device") or {}
    where = ctx.get("Area") if ctx.get("InWild") else "town/home"
    bits = [
        f"where: {where} ({ctx.get('Position', '?')})",
        f"rolls {ctx.get('Rolls', '?')}",
        f"found {ctx.get('Discovered', '?')}",
        f"rebirths {ctx.get('Rebirths', '?')}",
        f"luck x{ctx.get('Luck', '?')}",
        f"{ctx.get('SessionMin', '?')} min in",
        ("phone/tablet" if device.get("Touch") and not device.get("Keyboard") else "PC") + f" {device.get('Viewport', '')}".rstrip(),
        f"v{note.get('PlaceVersion', '?')}",
    ]
    return " | ".join(bits)


def main() -> None:
    key = os.environ.get("ROBLOX_API_KEY", "")
    if not key:
        sys.exit("ROBLOX_API_KEY is not set.")
    OUT.mkdir(parents=True, exist_ok=True)
    saved_path = OUT / "player_notes.json"
    notes: dict[str, dict] = {}
    if saved_path.exists():
        notes = {note["Key"]: note for note in json.loads(saved_path.read_text(encoding="utf-8"))}

    new = 0
    listed = list_keys(key)
    # A note deleted from the store (a player asked for their data to go) goes from here too.
    notes = {entry_key: notes[entry_key] for entry_key in listed if entry_key in notes}
    for entry_key in listed:
        if entry_key in notes:
            continue
        note = get_entry(entry_key, key)
        if isinstance(note, dict):
            note["Key"] = entry_key
            notes[entry_key] = note
            new += 1

    ordered = sorted(notes.values(), key=lambda n: (n.get("Time", 0), n["Key"]))
    saved_path.write_text(json.dumps(ordered, indent=2, ensure_ascii=False), encoding="utf-8")

    lines = [f"# Player notes ({len(ordered)} total, {new} new this run)", ""]
    lines += [f"From {len({n.get('UserId') for n in ordered})} players", ""]
    for kind in ORDER:
        group = [n for n in reversed(ordered) if (n.get("Category") or "Other") == kind]
        if not group:
            continue
        lines += [f"## {kind} ({len(group)})", ""]
        for note in group:
            stamp = time.strftime("%b %d %H:%M", time.localtime(note.get("Time", 0)))
            text = (note.get("Text") or "").replace("\n", " ")
            lines += [f"- {stamp}: {text}", f"  - {describe(note)}"]
        lines.append("")
    (OUT / "PLAYER_NOTES.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"{len(ordered)} notes ({new} new) -> {OUT / 'PLAYER_NOTES.md'}")


if __name__ == "__main__":
    main()

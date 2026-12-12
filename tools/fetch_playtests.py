"""Download the testers' playtest sessions (Config.PlaytestLog, PlaytestAnalyticsService) from the
live game's data store and compare how each tester plays.

    python tools/fetch_playtests.py            download new and updated sessions, then report
    python tools/fetch_playtests.py --report   report from what is already downloaded
    python tools/fetch_playtests.py --forget <userId>
                                               delete that tester's local copies (a data deletion
                                               request: also remove their entries from the store)

Reads every entry of the PlaytestSessions_v1 standard data store through Open Cloud. Writes
  work/playtests/raw/<userId>_<session>.json    each session as saved (rewritten while it grows)
  work/playtests/<name>/<session>/              its PLAYTEST_SESSION.json, _SUMMARY.md, _PURCHASES.csv
  work/playtests/PLAYSTYLES.md                  one section per tester, sessions side by side
work/ is git-ignored: the sessions carry testers' usernames.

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
from collections import defaultdict
from pathlib import Path

UNIVERSE_ID = "10781656581"
STORE = "PlaytestSessions_v1"
BASE = f"https://apis.roblox.com/datastores/v1/universes/{UNIVERSE_ID}/standard-datastores/datastore/entries"
OUT = Path(__file__).resolve().parent.parent / "work" / "playtests"
RAW = OUT / "raw"


def request(url: str, key: str):
    req = urllib.request.Request(url, headers={"x-api-key": key, "User-Agent": "seal-a-curse-tools"})
    # Open Cloud allows 20 MB of reads a minute: back off through a whole window on 429.
    waits = [2, 5, 10, 20, 30, 60]
    for attempt in range(len(waits) + 1):
        try:
            with urllib.request.urlopen(req, timeout=60) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as err:
            if err.code == 429 and attempt < len(waits):
                time.sleep(waits[attempt])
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
    value = request(f"{BASE}/entry?{query}", key)
    # The game stores a JSON string; Open Cloud hands it back as a JSON string value.
    return json.loads(value) if isinstance(value, str) else value


def download(key: str) -> tuple[int, int]:
    """Fetches every session not yet final on disk. Returns (fetched, skipped)."""
    RAW.mkdir(parents=True, exist_ok=True)
    fetched = skipped = 0
    for entry_key in list_keys(key):
        path = RAW / f"{entry_key}.json"
        if path.exists():
            try:
                if json.loads(path.read_text(encoding="utf-8")).get("Final"):
                    skipped += 1
                    continue
            except (OSError, ValueError):
                pass
        try:
            entry = get_entry(entry_key, key)
        except urllib.error.HTTPError as err:
            if err.code == 404:  # deleted since the listing
                continue
            raise
        if isinstance(entry, dict):
            path.write_text(json.dumps(entry, ensure_ascii=False), encoding="utf-8")
            fetched += 1
    return fetched, skipped


# ---------------------------------------------------------------- report

def minutes(seconds: float) -> str:
    return f"{seconds / 60:.0f} min"


def compact(value: float) -> str:
    for size, suffix in ((1e12, "T"), (1e9, "B"), (1e6, "M"), (1e3, "K")):
        if abs(value) >= size:
            return f"{value / size:.1f}{suffix}"
    return f"{value:.0f}"


def session_stats(session: dict) -> dict:
    duration = session.get("DurationSec") or 0
    activity = session.get("Activity") or {}
    tracked = sum(activity.values()) or 1
    snapshots = session.get("Snapshots") or []
    last = snapshots[-1] if snapshots else {}
    first = snapshots[0] if snapshots else {}
    milestones = session.get("Milestones") or []
    events = session.get("Events") or []
    purchases = [p for p in session.get("Purchases") or [] if p.get("Ok")]

    spent: dict[str, float] = defaultdict(float)
    bought: dict[str, int] = defaultdict(int)
    for row in purchases:
        if (row.get("Currency") or "CE") == "CE":
            spent[row.get("System") or "?"] += row.get("Price") or 0
        bought[row.get("System") or "?"] += 1

    def labelled(prefix: str) -> list[str]:
        return [f"{m.get('Elapsed')} {m.get('Label')[len(prefix):].strip()}" + (f" ({m['Detail']})" if m.get("Detail") and prefix != "Rebirth" else "")
                for m in milestones if str(m.get("Label", "")).startswith(prefix)]

    auto = [s.get("AutoRoll") for s in snapshots if "AutoRoll" in s]
    meta = session.get("Meta") or {}
    captures = meta.get("HuntCaptures")
    if captures is None and events:
        captures = sum(1 for e in events if e.get("Kind") == "Capture")
    return {
        "Id": session.get("SessionId", "?"),
        "Started": session.get("StartedAtUnix") or 0,
        "Duration": duration,
        "Share": {k: v / tracked for k, v in activity.items() if v > 0},
        "AutoRollOn": sum(1 for a in auto if a),
        "AutoRollSeen": len(auto),
        "Captures": captures,
        "Rebirths": labelled("Rebirth"),
        "Gifts": labelled("Gift:"),
        "Products": labelled("Product:") + labelled("Pass:"),
        "Codex": labelled("Codex reward"),
        "HopIn": any(m.get("Label") == "Arrived from the anti-AFK hop" for m in milestones),
        "Spent": dict(spent),
        "Bought": dict(bought),
        "LongestGap": (session.get("Meta") or {}).get("LongestGapMin") or 0,
        "Start": first,
        "End": last,
    }


def tester_section(name: str, user_id: str, entries: list[dict]) -> list[str]:
    stats = sorted((session_stats(e["Session"]) for e in entries), key=lambda s: s["Started"])
    total = sum(s["Duration"] for s in stats)
    share: dict[str, float] = defaultdict(float)
    for s in stats:
        for k, v in s["Share"].items():
            share[k] += v * s["Duration"]
    spent: dict[str, float] = defaultdict(float)
    for s in stats:
        for k, v in s["Spent"].items():
            spent[k] += v
    end = stats[-1]["End"] if stats else {}

    lines = [f"## {name} ({user_id})", ""]
    lines.append(f"- **Played** {minutes(total)} in {len(stats)} session(s)"
                 + (f", {sum(1 for s in stats if s['HopIn'])} after an anti-AFK hop" if any(s["HopIn"] for s in stats) else ""))
    if total:
        parts = sorted(((v / total, k) for k, v in share.items()), reverse=True)
        lines.append("- **Time spent** " + ", ".join(f"{k} {p:.0%}" for p, k in parts if p >= 0.01))
    seen = sum(s["AutoRollSeen"] for s in stats)
    if seen:
        lines.append(f"- **Auto Roll on** in {sum(s['AutoRollOn'] for s in stats) / seen:.0%} of minute snapshots")
    captures = [s["Captures"] for s in stats if s["Captures"] is not None]
    if captures:
        missing = len(stats) - len(captures)
        lines.append(f"- **Wild captures** {sum(captures)}" + (f" ({missing} session(s) without a count)" if missing else ""))
    if end:
        lines.append(
            f"- **Now** Rebirth {end.get('Rebirths', '?')}, {compact(end.get('IncomePerSec') or 0)} CE/s, "
            f"Codex {end.get('CodexFound', '?')} found, {end.get('HugeFound', '?')} Huge, {end.get('TitanicFound', '?')} Titanic, "
            f"Core Luck {end.get('CoreLuck', '?')}, passes: {', '.join(end.get('Passes') or []) or 'none'}"
        )
    if spent:
        total_spent = sum(spent.values()) or 1
        lines.append("- **CE spent on** " + ", ".join(
            f"{k} {compact(v)} ({v / total_spent:.0%})" for k, v in sorted(spent.items(), key=lambda kv: -kv[1])))
    lines.append(f"- **Longest stretch with nothing new** {max((s['LongestGap'] for s in stats), default=0):.1f} min")
    lines += ["", "| Session | Length | Rebirths (time in session) | Gifts | Bought with Robux / codes |", "|---|---|---|---|---|"]
    for s in stats:
        day = time.strftime("%b %d %H:%M", time.localtime(s["Started"])) if s["Started"] else "?"
        lines.append(
            f"| {day} | {minutes(s['Duration'])} | {', '.join(s['Rebirths']) or '-'} | "
            f"{len(s['Gifts'])} | {', '.join(s['Products']) or '-'} |"
        )
    lines.append("")
    return lines


def report() -> Path:
    by_user: dict[str, list[dict]] = defaultdict(list)
    for path in sorted(RAW.glob("*.json")):
        entry = json.loads(path.read_text(encoding="utf-8"))
        files = entry.get("Files") or {}
        session = json.loads(files.get("PLAYTEST_SESSION.json") or "{}")
        name = entry.get("Name") or "?"
        folder = OUT / name / (entry.get("SessionId") or path.stem)
        folder.mkdir(parents=True, exist_ok=True)
        for file_name, body in files.items():
            (folder / file_name).write_text(body, encoding="utf-8")
        by_user[str(entry.get("UserId", "?"))].append({"Name": name, "Session": session, "Final": entry.get("Final")})

    lines = ["# How the testers play", "",
             f"{sum(len(v) for v in by_user.values())} sessions from {len(by_user)} tester(s). "
             "Time spent is from the server's activity tracking (Afk = no input for 60 s, as the "
             "anti-AFK uses). A session still running shows what was saved so far (every 5 min).", ""]
    for user_id, entries in sorted(by_user.items(), key=lambda kv: -sum(e["Session"].get("DurationSec") or 0 for e in kv[1])):
        lines += tester_section(entries[-1]["Name"], user_id, entries)
    path = OUT / "PLAYSTYLES.md"
    OUT.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines), encoding="utf-8")
    return path


def forget(user_id: str) -> None:
    """Deletes a tester's downloaded sessions and their exported folders, then rebuilds the report."""
    names = set()
    for path in RAW.glob(f"{user_id}_*.json"):
        try:
            names.add(json.loads(path.read_text(encoding="utf-8")).get("Name") or "")
        except (OSError, ValueError):
            pass
        path.unlink()
    import shutil
    for name in filter(None, names):
        shutil.rmtree(OUT / name, ignore_errors=True)
    print(f"removed local copies for {user_id} ({', '.join(sorted(filter(None, names))) or 'no sessions'})")


def main() -> None:
    if "--forget" in sys.argv:
        index = sys.argv.index("--forget")
        if index + 1 >= len(sys.argv):
            sys.exit("usage: --forget <userId>")
        forget(sys.argv[index + 1])
        print(f"report -> {report()}")
        return
    if "--report" not in sys.argv:
        key = os.environ.get("ROBLOX_API_KEY", "")
        if not key:
            sys.exit("ROBLOX_API_KEY is not set.")
        fetched, skipped = download(key)
        print(f"{fetched} session(s) downloaded, {skipped} already complete")
    print(f"report -> {report()}")


if __name__ == "__main__":
    main()

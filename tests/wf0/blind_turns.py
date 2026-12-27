"""Operator only. Emit one turn, never the grading columns or future turns."""
import argparse
import hashlib
import json
import re
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

PIN = "369f193d90ee512cf4e30f48ee00da0975cf27eeaaa7fe3e335266385db657e8"
D0 = date(2026, 12, 7)
CASES = "1 2 3 4 5 6 7 8 9a 9b 10 11 12 13 14 15 16 17 18a 18b 18c 19 20a 20b 21".split()
COUNTS = [7,5,3,2,2,2,3,1,1,1,2,1,1,1,1,2,2,3,3,3,3,1,2,1,3]


def turns():
    source = Path(__file__).with_name("WORK_FIDELITY_SCENARIOS.md").read_bytes()
    if hashlib.sha256(source).hexdigest() != PIN:
        raise ValueError("unrecognized frozen matrix")
    out = {key: [] for key in CASES}

    def add(message, clock=None, day=0, role="user"):
        stamp = None
        if clock:
            stamp = datetime.fromisoformat(f"{D0 + timedelta(days=day)}T{clock}").replace(
                tzinfo=ZoneInfo("America/Chicago")).isoformat()
        out[key].append(dict(role=role, text=message, occurred_at=stamp))

    key = None
    for line in source.decode().splitlines():
        heading = re.match(r"### (10|[1-9])\. ", line)
        if heading:
            key = heading[1] if heading[1] != "9" else "9a"
        if line.startswith("**9b "):
            key = "9b"
        if not key or not re.match(r"\| \d+[abc]? \|", line):
            continue
        number, col, msg = [x.strip() for x in line.split("|")[1:4]]
        if col.startswith("D0") and number.isdigit() and int(number) < 10:
            day, clock = col.split()
            add(msg.removeprefix("«").removesuffix("»"), clock, int(day[3:] or 0))
        elif col in ("X", "Y"):
            if number in ("1", "2"):
                add(re.search("«([^»]+)»", msg)[1])
        elif number in out:
            key = number
            if key == "15":
                prior, reply = re.findall("«([^»]+)»", col)
                add(prior, role="assistant")
                add(reply)
            elif key in ("11", "12", "13", "14"):
                add(col if key == "13" else re.search("«([^»]+)»", col)[1])
            else:
                for day, clock, message in re.findall(r"(?:D0\+(\d+) )?(\d\d:\d\d) «([^»]+)»", col):
                    add(message, clock, int(day or 1))
                if key in ("16", "17", "18a", "18b", "18c"):
                    add("Me voy, 11:30", "11:30", 1)
    if list(map(len, out.values())) != COUNTS:
        raise ValueError({k: len(v) for k,v in out.items()})
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("case", choices=CASES)
    parser.add_argument("turn", type=int)
    args = parser.parse_args()
    group = turns()[args.case]
    if not 1 <= args.turn <= len(group):
        parser.error("turn out of range")
    print(json.dumps(group[args.turn-1], ensure_ascii=False))

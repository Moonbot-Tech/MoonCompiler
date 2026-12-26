"""One atomic checkpoint per Pulse coverage task, including its original process logs."""
from __future__ import annotations

import gzip
import hashlib
import json
from pathlib import Path


def digest(value) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


class Coverage:
    """A checkpoint belongs to this exact measurement plan. A/A and confirmation always run afresh."""

    def __init__(self, root: Path, output: Path, plan: dict) -> None:
        self.output = output
        self.identity = digest(plan)
        self.directory = root / self.identity
        generation = 0
        while (self.directory / "COMPLETE").exists():
            generation += 1
            self.directory = root / f"{self.identity}-{generation}"
        self.directory.mkdir(parents=True, exist_ok=True)
        self.restored = 0

    def finish(self) -> None:
        (self.directory / "COMPLETE").touch()

    def path(self, tag: str, task: tuple) -> Path:
        index, item, repeat = task
        cases = item if isinstance(item, list) else [item]
        names = [(case.program, case.name) for case in cases]
        key = digest([self.identity, tag, index, repeat, names])
        return self.directory / f"{key}.gz"

    def save(self, path: Path, records: list[dict]) -> None:
        names = {row["log"] for row in evidence(records)}
        logs = {name: Path(name).read_bytes().decode("utf-8") for name in names}
        data = json.dumps([path.stem, str(self.output), records, logs], separators=(",", ":"))
        tmp = path.with_suffix(".tmp")
        tmp.write_bytes(gzip.compress(data.encode(), compresslevel=1))
        tmp.replace(path)

    def restore(self, path: Path, iterations: dict) -> list[dict] | None:
        if not path.is_file():
            return None
        key, previous, rows, logs = json.loads(gzip.decompress(path.read_bytes()))
        if key != path.stem:
            raise ValueError("Pulse checkpoint belongs to another task")
        old = Path(previous)
        for row in rows:
            case = row["program"], row["case"]
            work = row["iterations"], row["duration_ms"]
            if not row["fixed_work"] or iterations.setdefault(case, work) != work:
                raise ValueError(f"Pulse checkpoint changed the calibrated work for {case}")
        for row in evidence(rows):
            log = row["log"]
            destination = self.output / Path(log).relative_to(old)
            if log in logs:
                if not destination.resolve().is_relative_to(self.output / "logs"):
                    raise ValueError("Pulse checkpoint log outside output")
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(logs.pop(log).encode())
            row["log"] = str(destination)
            if "executable" in row:
                row["executable"] = str(self.output / Path(row["executable"]).relative_to(old))
        self.restored += len(rows) // 2
        return rows


def evidence(rows):
    for row in rows:
        yield row
        yield from row.get("calibration_records", ())
        yield from row.get("rejected_pair_attempts", ())

"""Check that requirement IDs stay stable, against specs/requirements.lock.

The ledger lists every requirement ID ever issued, whether it is active or retired, and a
hash of the statement it tags. It works like `reserved` in protobuf: a removed rule's ID
stays in the ledger as retired, so no later change can give that number to another rule.

The check compares the drafts with the ledger, and the ledger with the base branch's ledger
(--base). It fails when:

- an ID issued on the base is missing from the ledger, or a retired ID is active again;
- a draft uses a retired ID, or an ID the ledger doesn't list;
- the ledger lists an active ID that no draft uses (retire it);
- a statement's text no longer matches its hash (record the change, see below);
- a new ID isn't above every number its draft has already issued;
- an ID now tags a statement that another ID tagged on the base (renumbering).

--update rewrites the ledger from the drafts: new IDs are added, IDs no draft uses any more
become retired, and changed statements get their new hash. A changed hash shows in the
ledger's diff, so reviewers see every rule whose text changed. A change of wording keeps its
ID; a change of meaning retires the ID and tags the rule with the next free number, so tests
that cite the old ID stop matching instead of silently testing something else (STYLE.md).

It reads each draft as kramdown-rfc renders it, like lint_requirements.py, so it needs
kramdown-rfc (run it in the Docker image).
"""

from __future__ import annotations

import argparse
import hashlib
import os
import re
import sys
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path

from lint_requirements import (
    ROOT,
    SPECS_DIR,
    RenderError,
    collapse,
    parse,
    render,
    short_name,
)

LEDGER = SPECS_DIR / "requirements.lock"
HEADER = (
    "# Every requirement ID ever issued: ID, status (active or retired) and a hash of its\n"
    "# statement. Never delete a line or reuse a retired ID (STYLE.md, Requirement IDs).\n"
    "# Rewrite it with: python3 scripts/check_requirement_ledger.py --update\n"
)
# The IDs this check owns: req-<draft>-<nnn>, as lint_requirements.py checks them.
REQ_ID = re.compile(r"^req-([a-z0-9-]+)-([0-9]{3})\Z")
STATUSES = ("active", "retired")
# Hex digits of SHA-256 kept per statement: enough to notice any edit, short enough to read.
HASH_LENGTH = 16
LINE = re.compile(rf"^(req-[a-z0-9-]+-[0-9]{{3}}) (active|retired) ([0-9a-f]{{{HASH_LENGTH}}})\Z")
LISTS = {"ul", "ol", "dl"}


@dataclass(frozen=True)
class Entry:
    """One ledger line: whether the ID is active or retired, and its statement's hash."""

    status: str
    digest: str


def sort_key(req_id: str) -> tuple[str, int]:
    """Order IDs by draft, then by number."""
    match = REQ_ID.match(req_id)
    return (match.group(1), int(match.group(2))) if match else (req_id, 0)


def parse_ledger(text: str, name: str = "ledger") -> tuple[dict[str, Entry], list[str]]:
    """Read a ledger, returning its entries and any malformed or duplicate lines."""
    entries: dict[str, Entry] = {}
    errors: list[str] = []
    for number, line in enumerate(text.split("\n"), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        match = LINE.match(" ".join(line.split()))
        if not match:
            errors.append(f"{name} line {number}: expected '<req-id> active|retired <hash>', got {line!r}")
        elif match.group(1) in entries:
            errors.append(f"{name} line {number}: duplicate {match.group(1)}")
        else:
            entries[match.group(1)] = Entry(match.group(2), match.group(3))
    return entries, errors


def format_ledger(entries: dict[str, Entry]) -> str:
    """Write a ledger, sorted by draft and number."""
    ids = sorted(entries, key=sort_key)
    return HEADER + "".join(f"{i} {entries[i].status} {entries[i].digest}\n" for i in ids)


def digest(text: str) -> str:
    """Hash a statement's rendered text, whitespace collapsed."""
    return hashlib.sha256(collapse(text).encode("utf-8")).hexdigest()[:HASH_LENGTH]


def statements(root: ET.Element) -> dict[str, str]:
    """Map each requirement ID anchored in a rendered draft to its statement's text.

    A statement ending in a colon introduces a list ("Servers MUST:" and its items), so the
    list right after it is part of the statement and of its hash.
    """
    found: dict[str, str] = {}
    for parent in root.iter():
        # Line markers are processing instructions between the blocks, not blocks.
        children = [child for child in parent if isinstance(child.tag, str)]
        for index, el in enumerate(children):
            anchor = el.get("anchor") or ""
            if not REQ_ID.match(anchor):
                continue
            text = collapse(statement_text(el))
            following = children[index + 1] if index + 1 < len(children) else None
            if text.endswith(":") and following is not None and is_list(following):
                text += " " + collapse(statement_text(following))
            found[anchor] = text
    return found


# Elements whose meaning is in an attribute rather than their text: a cross-reference such as
# {{credential-header}} renders as an empty <xref target="credential-header"/>.
REFERENCES = {"xref": "target", "eref": "target", "relref": "target", "iref": "item"}


def statement_text(el: ET.Element) -> str:
    """An element's text, with each reference's target written where it stands."""
    parts: list[str] = []
    if isinstance(el.tag, str) and el.tag in REFERENCES:
        parts.append(f"[{el.tag}:{el.get(REFERENCES[el.tag], '')}]")
    if isinstance(el.tag, str) and el.text:
        parts.append(el.text)
    for child in el:
        parts.append(statement_text(child))
        if child.tail:
            parts.append(child.tail)
    return "".join(parts)


def is_list(el: ET.Element) -> bool:
    """A list block: v3 ul, ol or dl, or v2's list wrapped in a t."""
    if el.tag in LISTS:
        return True
    children = [child for child in el if isinstance(child.tag, str)]
    return el.tag == "t" and len(children) == 1 and children[0].tag == "list"


def read_draft(path: Path) -> dict[str, str]:
    """Render one draft and return each of its IDs' statement hash."""
    return {req_id: digest(text) for req_id, text in statements(parse(render(path))).items()}


def relative(path: Path) -> str:
    """A path relative to the repository, for messages."""
    try:
        return path.relative_to(ROOT).as_posix()
    except ValueError:
        return path.as_posix()


def read_drafts(paths: list[Path]) -> tuple[dict[str, str], list[str]]:
    """Render the drafts in parallel and return every ID's hash, with any problems."""

    def read(path: Path) -> tuple[dict[str, str], str | None]:
        try:
            return read_draft(path), None
        except RenderError as error:
            return {}, str(error)

    with ThreadPoolExecutor(max_workers=min(8, os.cpu_count() or 1)) as pool:
        results = list(pool.map(read, paths))
    errors: list[str] = []
    found: dict[str, str] = {}
    for path, (ids, error) in zip(paths, results):
        rel = relative(path)
        if error:
            errors.append(f"{rel}: {error}")
            continue
        prefix = short_name(path)
        for req_id, value in ids.items():
            if sort_key(req_id)[0] != prefix:
                errors.append(f"{rel}: {req_id} belongs to another draft (expected req-{prefix}-<nnn>)")
            elif req_id in found:
                errors.append(f"{rel}: {req_id} is also used in another draft")
            else:
                found[req_id] = value
    return found, errors


def update(ledger: dict[str, Entry], drafts: dict[str, str]) -> tuple[dict[str, Entry], list[str]]:
    """Fold the drafts into the ledger. A retired ID never becomes active again."""
    entries = dict(ledger)
    errors: list[str] = []
    for req_id, entry in ledger.items():
        if req_id not in drafts and entry.status == "active":
            entries[req_id] = Entry("retired", entry.digest)
    for req_id, value in drafts.items():
        entry = ledger.get(req_id)
        if entry is not None and entry.status == "retired":
            errors.append(f"{req_id} is retired and can't be used again: tag the rule with the next free number")
        else:
            entries[req_id] = Entry("active", value)
    return entries, errors


def check(base: dict[str, Entry], ledger: dict[str, Entry], drafts: dict[str, str]) -> list[str]:
    """Compare the drafts with the ledger, and the ledger with the base branch's ledger."""
    errors: list[str] = []
    for req_id, entry in sorted(base.items(), key=lambda item: sort_key(item[0])):
        if req_id not in ledger:
            errors.append(f"{req_id} was issued on the base branch and is missing from the ledger: never delete a line")
        elif entry.status == "retired" and ledger[req_id].status == "active":
            errors.append(f"{req_id} is retired on the base branch and can't become active again")

    for req_id in sorted(drafts, key=sort_key):
        entry = ledger.get(req_id)
        if entry is None:
            errors.append(f"{req_id} is not in the ledger: run --update")
        elif entry.status == "retired":
            errors.append(f"{req_id} is retired and can't be used again: tag the rule with the next free number")
        elif entry.digest != drafts[req_id]:
            errors.append(
                f"{req_id}'s statement changed: run --update to record it. If its meaning changed, "
                "retire the ID and tag the rule with the next free number"
            )
    for req_id in sorted(ledger, key=sort_key):
        if ledger[req_id].status == "active" and req_id not in drafts:
            errors.append(f"{req_id} is active in the ledger but no draft uses it: run --update to retire it")

    # Renumbering: an ID that now tags a statement another ID tagged on the base, which that
    # ID no longer tags. Identical rules under two IDs on the base stay allowed.
    for req_id in sorted(drafts, key=sort_key):
        value = drafts[req_id]
        if req_id in base and base[req_id].digest == value:
            continue
        draft = sort_key(req_id)[0]
        for other in sorted(base, key=sort_key):
            if sort_key(other)[0] != draft:
                # Another draft may state the same rule under its own ID.
                continue
            # Only active IDs can be renumbered: a retired rule's text may come back under a
            # new number, since its own ID can't be used again.
            if (
                other != req_id
                and base[other].status == "active"
                and base[other].digest == value
                and drafts.get(other) != value
            ):
                errors.append(
                    f"{req_id} now tags the statement {other} tagged on the base branch: "
                    f"keep {other} on it instead of renumbering"
                )
                break

    # The highest number each draft issued on the base, retired ones included.
    issued: dict[str, int] = {}
    for req_id in base:
        draft, number = sort_key(req_id)
        issued[draft] = max(issued.get(draft, 0), number)
    for req_id in sorted(set(ledger) - set(base), key=sort_key):
        draft, number = sort_key(req_id)
        top = issued.get(draft, 0)
        if number <= top:
            errors.append(
                f"{req_id} is new, but req-{draft} already issued up to {top:03d} on the base "
                f"branch: take req-{draft}-{top + 1:03d} or later"
            )
    return errors


def changed(base: dict[str, Entry], ledger: dict[str, Entry]) -> list[str]:
    """Active IDs whose statement changed since the base, for reviewers."""
    return [
        req_id
        for req_id in sorted(ledger, key=sort_key)
        if req_id in base and ledger[req_id].status == "active" and base[req_id].digest != ledger[req_id].digest
    ]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--base", type=Path, help="the base branch's ledger (omit when the base has none)")
    parser.add_argument("--ledger", type=Path, default=LEDGER, help="the ledger (default: specs/requirements.lock)")
    parser.add_argument("--update", action="store_true", help="rewrite the ledger from the drafts")
    parser.add_argument("paths", nargs="*", type=Path, help="drafts to read (default: every draft in specs/)")
    args = parser.parse_args(argv)

    paths = [p.resolve() for p in args.paths] or sorted(SPECS_DIR.rglob("*.md"))
    drafts, errors = read_drafts(paths)
    # With drafts named, only their IDs are checked or updated; the rest of the ledger stays.
    scope = {short_name(path) for path in paths} if args.paths else None
    ledger: dict[str, Entry] = {}
    if args.ledger.exists():
        ledger, ledger_errors = parse_ledger(args.ledger.read_text(encoding="utf-8"), relative(args.ledger))
        errors += ledger_errors
    base: dict[str, Entry] = {}
    if args.base is not None:
        base, base_errors = parse_ledger(args.base.read_text(encoding="utf-8"), "base ledger")
        errors += base_errors
    if errors:
        print("\n".join(f"error: {e}" for e in errors))
        return 1

    outside = {} if scope is None else {i: e for i, e in ledger.items() if sort_key(i)[0] not in scope}
    ledger = {i: e for i, e in ledger.items() if i not in outside}
    base = {i: e for i, e in base.items() if scope is None or sort_key(i)[0] in scope}

    if args.update:
        ledger, errors = update(ledger, drafts)
        args.ledger.write_text(format_ledger({**outside, **ledger}), encoding="utf-8")
        active = sum(entry.status == "active" for entry in ledger.values())
        print(f"Wrote {relative(args.ledger)}: {active} active, {len(ledger) - active} retired")
        if errors:
            print("\n".join(f"error: {e}" for e in errors))
            return 1

    for req_id in changed(base, ledger):
        print(f"note: {req_id}'s statement changed since the base branch")
    errors = check(base, ledger, drafts)
    if errors:
        print("\n".join(f"error: {e}" for e in errors))
        print(f"\n{len(errors)} requirement ID ledger problem(s). See STYLE.md (Requirement IDs).")
        return 1
    print(f"Requirement ID ledger: {len(drafts)} active IDs match {relative(args.ledger)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

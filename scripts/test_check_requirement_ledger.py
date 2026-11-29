"""Tests for check_requirement_ledger.py"""

from pathlib import Path

from check_requirement_ledger import (
    HEADER,
    Entry,
    changed,
    check,
    digest,
    format_ledger,
    main,
    parse_ledger,
    read_draft,
    update,
)

A = "a" * 16
B = "b" * 16


def write_spec(tmp_path: Path, body: str, name: str = "draft-test-charge-00.md") -> Path:
    """Write a draft with minimal frontmatter and return its path."""
    spec = tmp_path / name
    spec.write_text("---\ntitle: Test\nversion: 00\n---\n\n--- middle\n\n" + body)
    return spec


class TestLedgerFile:
    def test_round_trip_sorts_by_draft_and_number(self):
        entries = {
            "req-test-charge-010": Entry("active", A),
            "req-core-002": Entry("retired", B),
            "req-test-charge-002": Entry("active", A),
        }
        text = format_ledger(entries)
        assert text.startswith(HEADER)
        assert text.removeprefix(HEADER).split("\n")[:3] == [
            f"req-core-002 retired {B}",
            f"req-test-charge-002 active {A}",
            f"req-test-charge-010 active {A}",
        ]
        assert parse_ledger(text) == (entries, [])

    def test_malformed_and_duplicate_lines(self):
        entries, errors = parse_ledger(
            f"req-core-001 active {A}\nreq-core-001 retired {A}\nreq-core-2 active {A}\nreq-core-003 gone {A}\n"
        )
        assert entries == {"req-core-001": Entry("active", A)}
        assert len(errors) == 3
        assert "duplicate req-core-001" in errors[0]


class TestUpdate:
    def test_adds_retires_and_rehashes(self):
        ledger = {"req-core-001": Entry("active", A), "req-core-002": Entry("active", A)}
        entries, errors = update(ledger, {"req-core-001": B, "req-core-003": A})
        assert errors == []
        assert entries == {
            "req-core-001": Entry("active", B),
            "req-core-002": Entry("retired", A),
            "req-core-003": Entry("active", A),
        }

    def test_never_reactivates(self):
        entries, errors = update({"req-core-001": Entry("retired", A)}, {"req-core-001": A})
        assert entries == {"req-core-001": Entry("retired", A)}
        assert "retired" in errors[0]


class TestCheck:
    def test_clean(self):
        ledger = {"req-core-001": Entry("active", A), "req-core-002": Entry("retired", B)}
        assert check(ledger, ledger, {"req-core-001": A}) == []

    def test_first_ledger_has_no_base(self):
        assert check({}, {"req-core-001": Entry("active", A)}, {"req-core-001": A}) == []

    def test_deleted_line(self):
        base = {"req-core-001": Entry("active", A), "req-core-002": Entry("retired", A)}
        errors = check(base, {"req-core-001": Entry("active", A)}, {"req-core-001": A})
        assert errors == [
            "req-core-002 was issued on the base branch and is missing from the ledger: never delete a line"
        ]

    def test_reactivated(self):
        base = {"req-core-001": Entry("retired", A)}
        errors = check(base, {"req-core-001": Entry("active", A)}, {"req-core-001": A})
        assert errors == ["req-core-001 is retired on the base branch and can't become active again"]

    def test_retired_id_in_draft(self):
        ledger = {"req-core-001": Entry("retired", A)}
        errors = check(ledger, ledger, {"req-core-001": A})
        assert errors == [
            "req-core-001 is retired and can't be used again: tag the rule with the next free number"
        ]

    def test_unlisted_id(self):
        assert check({}, {}, {"req-core-001": A}) == ["req-core-001 is not in the ledger: run --update"]

    def test_unrecorded_text_change(self):
        ledger = {"req-core-001": Entry("active", A)}
        errors = check(ledger, ledger, {"req-core-001": B})
        assert len(errors) == 1
        assert errors[0].startswith("req-core-001's statement changed: run --update")

    def test_recorded_text_change(self):
        base = {"req-core-001": Entry("active", A)}
        ledger = {"req-core-001": Entry("active", B)}
        assert check(base, ledger, {"req-core-001": B}) == []
        assert changed(base, ledger) == ["req-core-001"]

    def test_active_id_without_draft(self):
        ledger = {"req-core-001": Entry("active", A)}
        errors = check(ledger, ledger, {})
        assert errors == ["req-core-001 is active in the ledger but no draft uses it: run --update to retire it"]

    def test_renumbering_fails_after_update(self):
        # Shifting 001-002 to 002-003 retires 001 and gives 002 to another rule.
        base = {"req-core-001": Entry("active", A), "req-core-002": Entry("active", B)}
        drafts = {"req-core-002": A, "req-core-003": B}
        ledger, _ = update(base, drafts)
        assert check(base, ledger, drafts) == [
            ("req-core-002 now tags the statement req-core-001 tagged on the base branch: "
            "keep req-core-001 on it instead of renumbering"),
            ("req-core-003 now tags the statement req-core-002 tagged on the base branch: "
            "keep req-core-002 on it instead of renumbering"),
        ]

    def test_identical_rules_under_two_ids(self):
        base = {"req-core-001": Entry("active", A), "req-core-002": Entry("active", A)}
        drafts = {"req-core-001": A, "req-core-002": A, "req-core-003": A}
        ledger, _ = update(base, drafts)
        assert check(base, ledger, drafts) == []

    def test_new_id_below_issued(self):
        base = {"req-core-001": Entry("active", A), "req-core-005": Entry("retired", A)}
        ledger = {**base, "req-core-003": Entry("active", B)}
        errors = check(base, ledger, {"req-core-001": A, "req-core-003": B})
        assert errors == [
            ("req-core-003 is new, but req-core already issued up to 005 on the base branch: "
            "take req-core-006 or later")
        ]

    def test_retired_rule_returns_under_new_id(self):
        base = {"req-core-001": Entry("active", A), "req-core-002": Entry("retired", B)}
        drafts = {"req-core-001": A, "req-core-003": B}
        ledger, _ = update(base, drafts)
        assert check(base, ledger, drafts) == []

    def test_new_draft_numbered_from_zero(self):
        ledger = {"req-test-charge-000": Entry("active", A)}
        assert check({}, ledger, {"req-test-charge-000": A}) == [
            ("req-test-charge-000 is new, but req-test-charge already issued up to 000 on the base "
            "branch: take req-test-charge-001 or later")
        ]

    def test_same_rule_moves_to_another_draft(self):
        base = {"req-core-001": Entry("active", A)}
        drafts = {"req-test-charge-001": A}
        ledger, _ = update(base, drafts)
        assert check(base, ledger, drafts) == []

    def test_new_id_in_other_draft(self):
        base = {"req-core-005": Entry("active", A)}
        ledger = {**base, "req-test-charge-001": Entry("active", B)}
        assert check(base, ledger, {"req-core-005": A, "req-test-charge-001": B}) == []


class TestStatements:
    def test_paragraphs_list_items_and_introduced_lists(self, tmp_path):
        spec = write_spec(
            tmp_path,
            "Servers MUST verify the\ncredential.\n{: #req-test-charge-001}\n\n"
            "Clients MUST check:\n{: #req-test-charge-002}\n\n"
            "1. The amount\n2. The recipient\n\n"
            "- Clients SHOULD retry.\n  {: #req-test-charge-003}\n",
        )
        assert read_draft(spec) == {
            "req-test-charge-001": digest("Servers MUST verify the credential."),
            "req-test-charge-002": digest("Clients MUST check: The amount The recipient"),
            "req-test-charge-003": digest("Clients SHOULD retry."),
        }

    def test_reference_target_changes_hash(self, tmp_path):
        one = write_spec(tmp_path, "# A {#a}\n\n# B {#b}\n\nServers MUST follow {{a}}.\n{: #req-test-charge-001}\n")
        before = read_draft(one)
        one.write_text(one.read_text().replace("{{a}}", "{{b}}"))
        assert read_draft(one) != before

    def test_rewrap_keeps_hash(self, tmp_path):
        spec = write_spec(tmp_path, "Servers MUST verify\nthe credential.\n{: #req-test-charge-001}\n")
        assert read_draft(spec) == {"req-test-charge-001": digest("Servers MUST verify the credential.")}


class TestMain:
    def test_update_then_check(self, tmp_path):
        spec = write_spec(tmp_path, "Servers MUST verify it.\n{: #req-test-charge-001}\n")
        ledger = tmp_path / "requirements.lock"
        assert main(["--ledger", str(ledger), str(spec)]) == 1
        assert main(["--ledger", str(ledger), "--update", str(spec)]) == 0
        assert main(["--ledger", str(ledger), "--base", str(ledger), str(spec)]) == 0

        spec.write_text(spec.read_text().replace("verify it", "verify the credential"))
        base = tmp_path / "base.lock"
        base.write_text(ledger.read_text())
        assert main(["--ledger", str(ledger), "--base", str(base), str(spec)]) == 1
        assert main(["--ledger", str(ledger), "--update", str(spec)]) == 0
        assert main(["--ledger", str(ledger), "--base", str(base), str(spec)]) == 0

        # Renumbering passes --update but not the check against the base.
        base.write_text(ledger.read_text())
        spec.write_text(spec.read_text().replace("req-test-charge-001", "req-test-charge-002"))
        assert main(["--ledger", str(ledger), "--update", str(spec)]) == 0
        statuses = [line.split()[1] for line in ledger.read_text().splitlines() if not line.startswith("#")]
        assert statuses == ["retired", "active"]
        assert main(["--ledger", str(ledger), "--base", str(base), str(spec)]) == 1

    def test_named_drafts_leave_other_ids_alone(self, tmp_path):
        spec = write_spec(tmp_path, "Servers MUST verify it.\n{: #req-test-charge-001}\n")
        ledger = tmp_path / "requirements.lock"
        ledger.write_text(format_ledger({"req-core-001": Entry("active", A)}))
        assert main(["--ledger", str(ledger), "--update", str(spec)]) == 0
        entries, _ = parse_ledger(ledger.read_text())
        assert entries["req-core-001"] == Entry("active", A)
        assert entries["req-test-charge-001"].status == "active"
        assert main(["--ledger", str(ledger), "--base", str(ledger), str(spec)]) == 0

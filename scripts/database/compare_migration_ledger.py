#!/usr/bin/env python3
"""Compare repository migration files with SQL statements retained by Supabase."""

from __future__ import annotations

import argparse
import base64
import hashlib
import json
import re
import sys
from collections import defaultdict
from pathlib import Path


MIGRATION_RE = re.compile(r"^(\d{14})_(.+)\.sql$")
EXPECTED_REPO_ONLY = {
    "20270101120000_align_balance_sheet_rpc_period_scope",
    "20270101130000_reconcile_missing_worker_and_journal_migration_effects",
}


def normalize_sql(source: str) -> str:
    """Ignore SQL comments and formatting, including inside dollar-quoted code."""
    out: list[str] = []
    i = 0
    pending_space = False

    def emit(token: str) -> None:
        nonlocal pending_space
        if pending_space and out and not out[-1].endswith(" "):
            out.append(" ")
        out.append(token)
        pending_space = False

    while i < len(source):
        ch = source[i]
        nxt = source[i + 1] if i + 1 < len(source) else ""

        if ch.isspace():
            pending_space = True
            i += 1
            continue

        if ch == "-" and nxt == "-":
            i += 2
            while i < len(source) and source[i] not in "\r\n":
                i += 1
            pending_space = True
            continue

        if ch == "/" and nxt == "*":
            i += 2
            depth = 1
            while i < len(source) and depth:
                pair = source[i : i + 2]
                if pair == "/*":
                    depth += 1
                    i += 2
                elif pair == "*/":
                    depth -= 1
                    i += 2
                else:
                    i += 1
            pending_space = True
            continue

        if ch == "'":
            escape_string = (
                i > 0
                and source[i - 1] in "eE"
                and (i < 2 or not (source[i - 2].isalnum() or source[i - 2] == "_"))
            )
            end = i + 1
            while end < len(source):
                if escape_string and source[end] == "\\":
                    end = min(len(source), end + 2)
                    continue
                if source[end] == "'":
                    if end + 1 < len(source) and source[end + 1] == "'":
                        end += 2
                        continue
                    end += 1
                    break
                end += 1
            emit(source[i:end])
            i = end
            continue

        if ch == '"':
            end = i + 1
            while end < len(source):
                if source[end] == '"':
                    if end + 1 < len(source) and source[end + 1] == '"':
                        end += 2
                        continue
                    end += 1
                    break
                end += 1
            emit(source[i:end])
            i = end
            continue

        if ch == "$":
            match = re.match(r"\$[A-Za-z_][A-Za-z_0-9]*\$|\$\$", source[i:])
            if match:
                tag = match.group(0)
                body_start = i + len(tag)
                close = source.find(tag, body_start)
                if close < 0:
                    emit(source[i:])
                    break
                body = normalize_sql(source[body_start:close])
                emit(tag + body + tag)
                i = close + len(tag)
                continue

        emit(ch)
        i += 1

    return "".join(out).strip()


def git_blob_sha(data: bytes) -> str:
    header = b"blob " + str(len(data)).encode("ascii") + b"\0"
    return hashlib.sha1(header + data).hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("ledger_tsv", type=Path)
    parser.add_argument("--output", type=Path, default=Path("migration-ledger-audit.json"))
    args = parser.parse_args()

    migration_dir = Path("supabase/migrations")
    files_by_version: dict[str, Path] = {}
    duplicate_repo_versions: list[str] = []
    for path in sorted(migration_dir.glob("*.sql")):
        match = MIGRATION_RE.match(path.name)
        if not match:
            continue
        version = match.group(1)
        if version in files_by_version:
            duplicate_repo_versions.append(version)
        else:
            files_by_version[version] = path

    ledger: dict[str, dict] = {}
    for line_number, line in enumerate(args.ledger_tsv.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip():
            continue
        fields = line.split("|", 3)
        if len(fields) != 4:
            raise ValueError(f"Malformed ledger export at line {line_number}")
        version, name, statement_count, encoded_sql = fields
        if version in ledger:
            raise ValueError(f"Duplicate production migration version: {version}")
        sql_bytes = base64.b64decode(encoded_sql, validate=True) if encoded_sql else b""
        ledger[version] = {
            "name": name,
            "statement_count": int(statement_count),
            "sql": sql_bytes,
        }

    missing_files: list[dict] = []
    filename_mismatches: list[dict] = []
    body_differences: list[dict] = []
    exact_count = 0
    normalized_count = 0

    for version, row in sorted(ledger.items()):
        expected_name = f"{version}_{row['name']}.sql"
        path = files_by_version.get(version)
        if path is None:
            missing_files.append({"version": version, "name": row["name"]})
            continue
        if path.name != expected_name:
            filename_mismatches.append(
                {"version": version, "expected": expected_name, "actual": path.name}
            )
        if row["statement_count"] != 1:
            body_differences.append(
                {
                    "version": version,
                    "name": row["name"],
                    "reason": "unexpected_statement_count",
                    "statement_count": row["statement_count"],
                }
            )
            continue

        file_bytes = path.read_bytes()
        ledger_bytes = row["sql"]
        if file_bytes == ledger_bytes:
            exact_count += 1
            normalized_count += 1
            continue

        try:
            same_normalized = normalize_sql(file_bytes.decode("utf-8")) == normalize_sql(
                ledger_bytes.decode("utf-8")
            )
        except UnicodeDecodeError:
            same_normalized = False

        if same_normalized:
            normalized_count += 1
        else:
            body_differences.append(
                {
                    "version": version,
                    "name": row["name"],
                    "reason": "normalized_sql_differs",
                    "repository_bytes": len(file_bytes),
                    "ledger_bytes": len(ledger_bytes),
                    "repository_git_blob_sha": git_blob_sha(file_bytes),
                    "ledger_git_blob_sha": git_blob_sha(ledger_bytes),
                }
            )

    repo_only = sorted(
        f"{version}_{files_by_version[version].stem[15:]}"
        for version in files_by_version
        if version not in ledger
    )
    unexpected_repo_only = sorted(set(repo_only) - EXPECTED_REPO_ONLY)
    duplicate_names: dict[str, list[str]] = defaultdict(list)
    for version, row in sorted(ledger.items()):
        duplicate_names[row["name"]].append(version)
    duplicate_names = {
        name: versions for name, versions in duplicate_names.items() if len(versions) > 1
    }

    structural_errors = bool(
        missing_files
        or filename_mismatches
        or duplicate_repo_versions
        or unexpected_repo_only
        or len(ledger) != len(set(ledger))
    )
    report = {
        "source": "supabase_migrations.schema_migrations.statements[1]",
        "production_migration_rows": len(ledger),
        "repository_migration_files": len(files_by_version),
        "raw_byte_exact_matches": exact_count,
        "normalized_sql_matches": normalized_count,
        "normalized_sql_differences": len(body_differences),
        "missing_repository_files": missing_files,
        "filename_name_mismatches": filename_mismatches,
        "duplicate_repository_versions": sorted(set(duplicate_repo_versions)),
        "repository_only_migrations": repo_only,
        "unexpected_repository_only_migrations": unexpected_repo_only,
        "duplicate_production_names": duplicate_names,
        "unresolved_body_differences": body_differences,
        "structural_status": "fail" if structural_errors else "pass",
        "content_status": "review_required" if body_differences else "normalized_match",
    }

    args.output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(
        "Migration ledger audit: "
        f"{len(ledger)} production rows; {len(files_by_version)} repository files; "
        f"{exact_count} byte-exact; {normalized_count} normalized matches; "
        f"{len(body_differences)} unresolved SQL differences."
    )
    print(f"Structural status: {report['structural_status']}; content status: {report['content_status']}.")
    if body_differences:
        print("SQL differences requiring review:")
        for item in body_differences:
            print(f"  {item['version']} {item['name']} ({item['reason']})")
    if structural_errors:
        print("Migration ledger/file structure does not reconcile.")
        return 2
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"Migration ledger audit failed: {type(exc).__name__}: {exc}", file=sys.stderr)
        raise SystemExit(2)

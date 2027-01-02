#!/usr/bin/env python3
"""Compare repository migration files with SQL statements retained by Supabase."""

from __future__ import annotations

import argparse
import difflib
import base64
import hashlib
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path


MIGRATION_RE = re.compile(r"^(\d{14})_(.+)\.sql$")
KNOWN_INCOMPLETE_LEDGER_BODIES = {
    "20261227133000": "Production ledger retains only a 69-byte declaration; the full historical body cannot be reconstructed from this row.",
}

EXPECTED_REPO_ONLY = {
    "20270101120000_align_balance_sheet_rpc_period_scope",
    "20270101130000_reconcile_missing_worker_and_journal_migration_effects",
    "20270102010000_require_configured_base_currency_for_ledger_reports",
    "20270102020000_reconcile_live_zakat_acl_and_audit_comment",
    "20270102030000_reconcile_live_trial_balance_currency_guard",
}

OVERLOAD_SIGNATURES = {
    "public.convert_currency": {
        "p_amount numeric, p_from_currency_code text, p_to_currency_code text",
        "p_company_id uuid, p_amount numeric, p_from_currency_code text, p_to_currency_code text, p_effective_at timestamp with time zone",
    },
    "public.get_trial_balance": {
        "p_company_id uuid, p_start_date date, p_end_date date",
        "p_company_id uuid, p_as_of_date date, p_period_id uuid, p_cash_box_id uuid, p_branch_id uuid, p_cost_center_id uuid",
    },
}


def normalize_sql(source: str) -> str:
    """Ignore SQL comments and formatting, including inside dollar-quoted code."""
    out: list[str] = []
    i = 0
    pending_space = False

    def emit(token: str) -> None:
        nonlocal pending_space
        previous = out[-1][-1] if out and out[-1] else ""
        first = token[0] if token else ""
        if (
            pending_space
            and out
            and first not in ",;.)]."
            and previous not in "([.,"
        ):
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
                emit("$dollar$" + body + "$dollar$")
                i = close + len(tag)
                continue

        emit(ch)
        i += 1

    code_segments: list[str] = []
    current_code: list[str] = []

    def flush_code() -> None:
        if not current_code:
            return
        code = "".join(current_code)
        code = re.sub(
            r"\bDEFAULT\s+NULL\s*::\s*[A-Za-z_][A-Za-z_0-9]*(?:\.[A-Za-z_][A-Za-z_0-9]*)?(?:\[\])?",
            "DEFAULT NULL",
            code,
            flags=re.IGNORECASE,
        )
        code = re.sub(r"\bSECURITY\s+INVOKER\b", "", code, flags=re.IGNORECASE)
        code = re.sub(
            r"\bSET\s+([a-z_][a-z_0-9.]*)\s*=\s*",
            r"SET \1 TO ",
            code,
            flags=re.IGNORECASE,
        )
        code = re.sub(
            r"\bCREATE\s+OR\s+REPLACE\s+FUNCTION\b",
            "CREATE FUNCTION",
            code,
            flags=re.IGNORECASE,
        )
        # Removing implicit SECURITY INVOKER can leave doubled whitespace.
        # Collapse whitespace only in unquoted SQL tokens; literal contents
        # are stored separately and remain byte-for-byte significant.
        code = re.sub(r"\s+", " ", code).strip()
        # Whitespace around SQL assignment/comparison equals is insignificant.
        code = re.sub(r"\s*=\s*", "=", code)
        code_segments.append(code.lower())
        current_code.clear()

    for token in out:
        if (
            token.startswith("'")
            and re.fullmatch(r"'[a-z_][a-z_0-9$]*'", token, re.IGNORECASE)
            and re.search(
                r"\bSET\s+[a-z_][a-z_0-9.]*\s*(?:TO|=)\s*(?:[a-z_][a-z_0-9$]*\s*,\s*)*$",
                "".join(current_code),
                re.IGNORECASE,
            )
        ):
            current_code.append(token[1:-1])
            continue
        if token.startswith(("'", '"', "$")):
            flush_code()
            code_segments.append(token)
        else:
            current_code.append(token)
    flush_code()
    return "".join(code_segments).strip()


def normalize_function_definition(source: str, *, strip_search_path: bool = True) -> str:
    """Compare function code while auditing search_path separately."""
    normalized = normalize_sql(source).rstrip(";").strip()
    header, marker, body = normalized.partition("as$dollar$")
    if not marker:
        return normalized
    header = re.sub(
        r"\btimestamptz\b",
        "timestamp with time zone",
        header,
        flags=re.IGNORECASE,
    )
    header = re.sub(
        r"(\bDEFAULT\s*'(?:''|[^'])*')\s*::\s*[a-z_][a-z_0-9]*(?:\.[a-z_][a-z_0-9]*)?(?:\[\])?",
        r"\1",
        header,
        flags=re.IGNORECASE,
    )
    if strip_search_path:
        header = re.sub(
            r"\s*\bSET\s+search_path\s+TO\s*(?:'[^']*'|[a-z_][a-z_0-9$]*)(?:\s*,\s*(?:'[^']*'|[a-z_][a-z_0-9$]*))*",
            "",
            header,
            flags=re.IGNORECASE,
        )
    # The SQL tokenizer can trim the separator before a dollar-quoted body.
    header = header.rstrip() + " "
    return header + marker + body


def compact_sql_fragment(source: str) -> str:
    """Remove formatting outside SQL string literals for replacement matching."""
    parts = re.split(r"('(?:''|[^'])*')", source)
    return "".join(
        part if part.startswith("'") else re.sub(r"\s+", "", part).lower()
        for part in parts
    )


def find_later_function_rewrite_candidates(
    function_name: str,
    after_version: str,
    ledger: dict[str, dict],
    repository_definition: str = "",
    historical_definition: str = "",
    live_definition: str = "",
) -> list[dict]:
    """Find later applied migrations that explicitly or generically rewrite this function."""
    leaf_name = function_name.rsplit(".", 1)[-1]
    proname_pattern = re.compile(
        r"\bproname\s*=\s*['\"]" + re.escape(leaf_name) + r"['\"]",
        re.IGNORECASE,
    )
    regprocedure_pattern = re.compile(
        r"['\"]" + re.escape(function_name) + r"\s*\(",
        re.IGNORECASE,
    )
    candidates: list[dict] = []
    repository_compact = compact_sql_fragment(repository_definition)
    historical_compact = compact_sql_fragment(historical_definition)
    live_compact = compact_sql_fragment(live_definition)
    for version, row in sorted(ledger.items()):
        if version <= after_version:
            continue
        sql = row["sql"].decode("utf-8", errors="replace")
        if not re.search(r"\bpg_get_functiondef\s*\(", sql, re.IGNORECASE):
            continue

        explicit_reference = bool(
            proname_pattern.search(sql) or regprocedure_pattern.search(sql)
        )
        matched_replacements: list[dict] = []
        for replacement in re.finditer(
            r"v_definition\s*:=\s*replace\s*\(\s*v_definition\s*,\s*'((?:''|[^'])*)'\s*,\s*'((?:''|[^'])*)'\s*\)",
            sql,
            re.IGNORECASE | re.DOTALL,
        ):
            old_value = replacement.group(1).replace("''", "'")
            new_value = replacement.group(2).replace("''", "'")
            old_normalized = compact_sql_fragment(old_value)
            new_normalized = compact_sql_fragment(new_value)
            if (
                old_normalized
                and new_normalized
                and old_normalized in repository_compact
                and old_normalized in historical_compact
                and new_normalized in live_compact
            ):
                matched_replacements.append(
                    {"old": old_normalized, "new": new_normalized}
                )

        audit_context_injection = (
            "v_injection" in sql.lower()
            and "app.device_id" in sql.lower()
            and "app.operation_id" in sql.lower()
            and "execute v_definition" in sql.lower()
            and "p_payload" in repository_definition.lower()
            and "p_operation_id" in repository_definition.lower()
            and "set_config('app.device_id'" in live_definition.lower()
            and "set_config('app.operation_id'" in live_definition.lower()
        )
        if explicit_reference or matched_replacements or audit_context_injection:
            candidate = {"version": version, "name": row["name"]}
            if explicit_reference:
                candidate["match"] = "explicit_function_reference"
            if matched_replacements:
                candidate["match"] = "applied_definition_replacement"
                candidate["matched_replacements"] = matched_replacements
            if audit_context_injection:
                candidate["match"] = "generic_audit_context_injection"
            candidates.append(candidate)
    return candidates


def find_later_function_drop_candidates(
    function_name: str,
    after_version: str,
    ledger: dict[str, dict],
) -> list[dict]:
    """Find later applied migrations that intentionally drop this function."""
    drop_pattern = re.compile(
        r"\bDROP\s+FUNCTION(?:\s+IF\s+EXISTS)?\s+"
        + re.escape(function_name)
        + r"\s*\(",
        re.IGNORECASE,
    )
    candidates: list[dict] = []
    for version, row in sorted(ledger.items()):
        if version <= after_version:
            continue
        sql = row["sql"].decode("utf-8", errors="replace")
        if drop_pattern.search(sql):
            candidates.append({"version": version, "name": row["name"]})
    return candidates


def git_blob_sha(data: bytes) -> str:
    header = b"blob " + str(len(data)).encode("ascii") + b"\0"
    return hashlib.sha1(header + data).hexdigest()


def extract_function_blocks(source: str) -> tuple[Counter, str]:
    """Compare function definitions as objects, independent of their file order."""
    start_pattern = re.compile(
        r"\bCREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+"
        r"([A-Za-z_][A-Za-z_0-9$]*(?:\.[A-Za-z_][A-Za-z_0-9$]*)?)\s*\(",
        re.IGNORECASE,
    )
    blocks: Counter = Counter()
    spans: list[tuple[int, int]] = []

    for match in start_pattern.finditer(source):
        if any(start <= match.start() < end for start, end in spans):
            continue
        as_match = re.search(
            r"\bAS\s+(\$[A-Za-z_][A-Za-z_0-9]*\$|\$\$)",
            source[match.end() :],
            re.IGNORECASE,
        )
        if not as_match:
            continue
        tag = as_match.group(1)
        body_start = match.end() + as_match.end()
        close = source.find(tag, body_start)
        end = -1
        while close >= 0:
            tail = re.match(r"\s*;", source[close + len(tag) :])
            if tail:
                end = close + len(tag) + tail.end()
                break
            if not normalize_sql(source[close + len(tag) :]):
                end = close + len(tag)
                break
            next_function = start_pattern.search(source, close + len(tag))
            if (
                next_function
                and not normalize_sql(source[close + len(tag) : next_function.start()])
            ):
                end = close + len(tag)
                break
            next_statement = re.match(
                r"\s*(?:CREATE|ALTER|DROP|GRANT|REVOKE|COMMENT|INSERT|UPDATE|DELETE|DO|BEGIN|COMMIT|SELECT|SET|RESET|TRUNCATE|WITH)\b",
                source[close + len(tag) :],
                re.IGNORECASE,
            )
            if next_statement:
                end = close + len(tag)
                break
            close = source.find(tag, close + len(tag))
        if end < 0:
            continue
        spans.append((match.start(), end))
        function_name = match.group(1).lower()
        if "." not in function_name:
            function_name = "public." + function_name
        blocks[(function_name, normalize_function_definition(source[match.start() : end], strip_search_path=False))] += 1

    residual_parts: list[str] = []
    cursor = 0
    for start, end in sorted(spans):
        residual_parts.append(source[cursor:start])
        cursor = end
    residual_parts.append(source[cursor:])
    return blocks, normalize_sql("".join(residual_parts))


def group_function_blocks(source: str) -> dict[str, list[str]]:
    blocks, _ = extract_function_blocks(source)
    grouped: dict[str, list[str]] = defaultdict(list)
    for (function_name, block), count in blocks.items():
        grouped[function_name].extend([block] * count)
    return dict(grouped)


def function_identity_arguments(block: str) -> str:
    """Return PostgreSQL-style named identity arguments from one CREATE FUNCTION block."""
    match = re.search(
        r"\bCREATE\s+(?:OR\s+REPLACE\s+)?FUNCTION\s+"
        r"[A-Za-z_][A-Za-z_0-9$]*(?:\.[A-Za-z_][A-Za-z_0-9$]*)?\s*\((.*?)\)\s*RETURNS\b",
        block,
        re.IGNORECASE | re.DOTALL,
    )
    if not match:
        raise ValueError("Could not parse function argument list from function definition")

    raw_arguments = match.group(1)
    arguments: list[str] = []
    current: list[str] = []
    depth = 0
    in_single = False
    i = 0
    while i < len(raw_arguments):
        ch = raw_arguments[i]
        if ch == "'" and (i + 1 >= len(raw_arguments) or raw_arguments[i + 1] != "'"):
            in_single = not in_single
        elif ch == "'" and in_single and i + 1 < len(raw_arguments) and raw_arguments[i + 1] == "'":
            current.extend([ch, raw_arguments[i + 1]])
            i += 2
            continue
        elif not in_single:
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            elif ch == "," and depth == 0:
                arguments.append("".join(current).strip())
                current.clear()
                i += 1
                continue
        current.append(ch)
        i += 1
    if current:
        arguments.append("".join(current).strip())

    identity: list[str] = []
    for argument in arguments:
        argument = re.split(r"\s+DEFAULT\s+|\s*:=\s*", argument, maxsplit=1, flags=re.IGNORECASE)[0].strip()
        argument = re.sub(r"^(?:IN|OUT|INOUT|VARIADIC)\s+", "", argument, flags=re.IGNORECASE)
        parts = argument.split(None, 1)
        if len(parts) != 2:
            raise ValueError(f"Could not parse function argument declaration: {argument}")
        name, type_name = parts
        type_name = re.sub(r"\btimestamptz\b", "timestamp with time zone", type_name, flags=re.IGNORECASE)
        type_name = re.sub(r"\s+", " ", type_name).strip().lower()
        identity.append(f"{name.lower()} {type_name}")
    return ", ".join(identity)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("ledger_tsv", type=Path)
    parser.add_argument("--output", type=Path, default=Path("migration-ledger-audit.json"))
    parser.add_argument("--live-functions", type=Path)
    parser.add_argument("--diff-output", type=Path, help="Write unified diffs for unresolved migration SQL differences")
    parser.add_argument("--recovered-output-dir", type=Path, help="Export exact ledger SQL bodies for review; does not modify repository files")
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

    latest_repository_functions: dict[str, dict] = {}
    for version, path in sorted(files_by_version.items()):
        grouped = group_function_blocks(path.read_text(encoding="utf-8"))
        for function_name, blocks in grouped.items():
            latest_repository_functions[function_name] = {"version": version, "blocks": blocks}

    latest_historical_functions: dict[str, dict] = {}
    latest_repository_overloads: dict[str, dict[str, dict]] = defaultdict(dict)
    latest_historical_overloads: dict[str, dict[str, dict]] = defaultdict(dict)
    for version, path in sorted(files_by_version.items()):
        grouped = group_function_blocks(path.read_text(encoding="utf-8"))
        for function_name, blocks in grouped.items():
            if function_name not in OVERLOAD_SIGNATURES:
                continue
            for block in blocks:
                identity_args = function_identity_arguments(block)
                latest_repository_overloads[function_name][identity_args] = {
                    "version": version, "block": block
                }

    for version, row in sorted(ledger.items()):
        historical_source = row["sql"].decode("utf-8")
        grouped = group_function_blocks(historical_source)
        for function_name, blocks in grouped.items():
            latest_historical_functions[function_name] = {"version": version, "blocks": blocks}
            if function_name not in OVERLOAD_SIGNATURES:
                continue
            for block in blocks:
                identity_args = function_identity_arguments(block)
                latest_historical_overloads[function_name][identity_args] = {
                    "version": version, "block": block
                }

    missing_files: list[dict] = []
    filename_mismatches: list[dict] = []
    body_differences: list[dict] = []
    known_incomplete_bodies: list[dict] = []
    object_set_matches: list[dict] = []
    review_diff_parts: list[str] = []
    recovered_migrations: list[dict] = []
    skipped_recoveries: list[dict] = []
    if args.recovered_output_dir:
        args.recovered_output_dir.mkdir(parents=True, exist_ok=True)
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
            if version in KNOWN_INCOMPLETE_LEDGER_BODIES:
                known_incomplete_bodies.append({
                    "version": version,
                    "name": row["name"],
                    "reason": KNOWN_INCOMPLETE_LEDGER_BODIES[version],
                    "ledger_bytes": len(ledger_bytes),
                    "repository_bytes": len(file_bytes),
                })
                skipped_recoveries.append({
                    "version": version,
                    "name": row["name"],
                    "reason": KNOWN_INCOMPLETE_LEDGER_BODIES[version],
                    "ledger_bytes": len(ledger_bytes),
                })
                continue
            file_blocks, file_residual = extract_function_blocks(file_bytes.decode("utf-8"))
            ledger_blocks, ledger_residual = extract_function_blocks(ledger_bytes.decode("utf-8"))
            if file_blocks == ledger_blocks and file_residual == ledger_residual:
                object_set_matches.append(
                    {
                        "version": version,
                        "name": row["name"],
                        "reason": "same_function_objects_and_non_function_sql_but_different_order_or_layout",
                        "function_names": sorted({key[0] for key in file_blocks}),
                    }
                )
            else:
                file_by_name: dict[str, Counter] = defaultdict(Counter)
                ledger_by_name: dict[str, Counter] = defaultdict(Counter)
                for (function_name, block), count in file_blocks.items():
                    file_by_name[function_name][block] += count
                for (function_name, block), count in ledger_blocks.items():
                    ledger_by_name[function_name][block] += count
                all_function_names = set(file_by_name) | set(ledger_by_name)
                changed_function_names = sorted(
                    name for name in all_function_names
                    if file_by_name[name] != ledger_by_name[name]
                )
                body_differences.append(
                    {
                        "version": version,
                        "name": row["name"],
                        "reason": "function_or_non_function_sql_differs",
                        "repository_bytes": len(file_bytes),
                        "ledger_bytes": len(ledger_bytes),
                        "repository_git_blob_sha": git_blob_sha(file_bytes),
                        "ledger_git_blob_sha": git_blob_sha(ledger_bytes),
                        "repository_function_names": sorted(file_by_name),
                        "ledger_function_names": sorted(ledger_by_name),
                        "changed_function_names": changed_function_names,
                        "function_object_sets_equal": file_blocks == ledger_blocks,
                        "non_function_sql_equal": file_residual == ledger_residual,
                    }
                )
                review_diff_parts.extend(
                    difflib.unified_diff(
                        ledger_bytes.decode("utf-8", errors="replace").splitlines(keepends=True),
                        file_bytes.decode("utf-8", errors="replace").splitlines(keepends=True),
                        fromfile=f"production-ledger/{version}_{row['name']}.sql",
                        tofile=f"repository/{path.name}",
                    )
                )
                if args.recovered_output_dir:
                    if version in KNOWN_INCOMPLETE_LEDGER_BODIES:
                        skipped_recoveries.append({
                            "version": version,
                            "name": row["name"],
                            "reason": KNOWN_INCOMPLETE_LEDGER_BODIES[version],
                            "ledger_bytes": len(ledger_bytes),
                        })
                    elif row["statement_count"] == 1:
                        recovered_path = args.recovered_output_dir / path.name
                        recovered_path.write_bytes(ledger_bytes)
                        recovered_migrations.append({
                            "version": version,
                            "name": row["name"],
                            "file": recovered_path.name,
                            "bytes": len(ledger_bytes),
                            "sha256": hashlib.sha256(ledger_bytes).hexdigest(),
                        })

    live_function_comparison = None
    if args.live_functions:
        live_functions: dict[str, list[dict]] = defaultdict(list)
        for line_number, line in enumerate(args.live_functions.read_text(encoding="utf-8").splitlines(), 1):
            if not line.strip():
                continue
            fields = line.split("|", 4)
            if len(fields) != 5:
                raise ValueError(f"Malformed live function export at line {line_number}")
            function_name, overload_count, identity_args, encoded_config, encoded_definition = fields
            config = base64.b64decode(encoded_config, validate=True).decode("utf-8") if encoded_config else ""
            definition = base64.b64decode(encoded_definition, validate=True).decode("utf-8")
            live_functions[function_name.lower()].append(
                {
                    "overload_count": int(overload_count),
                    "identity_args": identity_args,
                    "config": config,
                    "definition": definition,
                }
            )

        if not live_functions:
            raise ValueError("Live function export is empty; catalog comparison cannot be trusted")

        overload_signature_details: list[dict] = []
        for function_name, expected_signatures in sorted(OVERLOAD_SIGNATURES.items()):
            live_by_signature = {
                entry["identity_args"]: entry
                for entry in live_functions.get(function_name, [])
            }
            repo_by_signature = latest_repository_overloads.get(function_name, {})
            history_by_signature = latest_historical_overloads.get(function_name, {})
            signature_rows: list[dict] = []
            for identity_args in sorted(expected_signatures):
                repo_entry = repo_by_signature.get(identity_args)
                history_entry = history_by_signature.get(identity_args)
                live_entry = live_by_signature.get(identity_args)
                row = {
                    "identity_arguments": identity_args,
                    "repository_version": repo_entry["version"] if repo_entry else None,
                    "historical_version": history_entry["version"] if history_entry else None,
                    "live_present": live_entry is not None,
                }
                if repo_entry and live_entry:
                    row["matches_repository"] = (
                        compact_sql_fragment(normalize_function_definition(live_entry["definition"]))
                        == compact_sql_fragment(normalize_function_definition(repo_entry["block"]))
                    )
                else:
                    row["matches_repository"] = False
                if history_entry and live_entry:
                    row["matches_history"] = (
                        compact_sql_fragment(normalize_function_definition(live_entry["definition"]))
                        == compact_sql_fragment(normalize_function_definition(history_entry["block"]))
                    )
                else:
                    row["matches_history"] = False

                if not live_entry:
                    row["status"] = "missing_live_signature"
                elif not repo_entry:
                    row["status"] = "missing_repository_signature"
                elif row["matches_repository"] and row["matches_history"]:
                    row["status"] = "matches_repository_and_history"
                elif row["matches_repository"]:
                    row["status"] = "matches_repository_only"
                    row["classification"] = (
                        "forward_repository_definition_matches_live"
                        if repo_entry["version"] not in ledger
                        else "repository_definition_matches_live_but_history_differs"
                    )
                elif row["matches_history"]:
                    row["status"] = "matches_history_only"
                else:
                    row["status"] = "definition_drift"
                signature_rows.append(row)

            unexpected_live_signatures = sorted(set(live_by_signature) - expected_signatures)
            all_live_match_repository = all(
                row["live_present"] and row["matches_repository"]
                for row in signature_rows
            )
            overload_signature_details.append({
                "function": function_name,
                "expected_signatures": sorted(expected_signatures),
                "live_signatures": sorted(live_by_signature),
                "unexpected_live_signatures": unexpected_live_signatures,
                "signature_count_matches": (
                    set(live_by_signature) == expected_signatures
                    and len(live_by_signature) == len(expected_signatures)
                ),
                "status": (
                    "resolved"
                    if all_live_match_repository
                    and set(live_by_signature) == expected_signatures
                    and len(live_by_signature) == len(expected_signatures)
                    else "review_required"
                ),
                "overloads": signature_rows,
            })

        live_details: list[dict] = []
        for function_name, historical_entry in sorted(latest_historical_functions.items()):
            repository_entry = latest_repository_functions.get(function_name)
            live_entries = live_functions.get(function_name, [])
            repository_matches_history = (
                repository_entry is not None
                and sorted(compact_sql_fragment(normalize_function_definition(block)) for block in repository_entry["blocks"])
                == sorted(compact_sql_fragment(normalize_function_definition(block)) for block in historical_entry["blocks"])
            )
            detail = {
                "function": function_name,
                "latest_repository_version": repository_entry["version"] if repository_entry else None,
                "latest_historical_version": historical_entry["version"],
                "repository_matches_history": repository_matches_history,
                "identity_arguments": live_entries[0]["identity_args"] if len(live_entries) == 1 else None,
            }
            if not live_entries:
                detail["status"] = "missing_live_function"
            elif (
                len(live_entries) != 1
                or live_entries[0]["overload_count"] != 1
                or repository_entry is None
                or len(repository_entry["blocks"]) != 1
                or len(historical_entry["blocks"]) != 1
            ):
                detail["status"] = "ambiguous_or_multiple_overloads"
            else:
                live_definition = normalize_function_definition(live_entries[0]["definition"])
                repository_definition = normalize_function_definition(repository_entry["blocks"][0])
                historical_definition = normalize_function_definition(historical_entry["blocks"][0])
                matches_repository = (
                    compact_sql_fragment(live_definition)
                    == compact_sql_fragment(repository_definition)
                )
                matches_history = (
                    compact_sql_fragment(live_definition)
                    == compact_sql_fragment(historical_definition)
                )
                detail["later_migration_rewrite_candidates"] = find_later_function_rewrite_candidates(
                    function_name,
                    max(repository_entry["version"], historical_entry["version"]),
                    ledger,
                    repository_definition=repository_definition,
                    historical_definition=historical_definition,
                    live_definition=live_definition,
                )
                if matches_repository and matches_history:
                    detail["status"] = "matches_repository_and_history"
                elif matches_repository:
                    detail["status"] = "matches_repository_only"
                elif matches_history:
                    detail["status"] = "matches_history_only"
                else:
                    detail["status"] = "matches_neither"
            if detail["status"] == "matches_repository_and_history":
                detail["classification"] = "fully_consistent"
            elif detail["status"] == "matches_repository_only":
                if (
                    repository_entry is not None
                    and repository_entry["version"] > historical_entry["version"]
                ):
                    detail["classification"] = "forward_repository_definition_matches_live"
                else:
                    detail["classification"] = "repository_live_definition_not_in_history"
            elif detail["status"] == "matches_history_only":
                repository_version_is_pending = (
                    repository_entry is not None
                    and repository_entry["version"] not in ledger
                    and repository_entry["version"] > historical_entry["version"]
                )
                detail["classification"] = (
                    "pending_repository_function_change"
                    if repository_version_is_pending
                    else "repository_source_differs_from_live_and_history"
                )
            elif detail["status"] == "matches_neither":
                repository_version_is_pending = (
                    repository_entry is not None
                    and repository_entry["version"] not in ledger
                    and repository_entry["version"] > historical_entry["version"]
                )
                if repository_version_is_pending:
                    detail["classification"] = "pending_repository_function_change"
                elif detail.get("later_migration_rewrite_candidates"):
                    detail["classification"] = "later_migration_function_rewrite_candidate"
                else:
                    detail["classification"] = (
                        "live_definition_drift_not_in_repository_or_history"
                        if repository_matches_history
                        else "three_way_definition_divergence"
                    )
            elif detail["status"] == "missing_live_function":
                detail["later_migration_drop_candidates"] = find_later_function_drop_candidates(
                    function_name,
                    max(repository_entry["version"], historical_entry["version"]),
                    ledger,
                )
                detail["classification"] = (
                    "expected_later_function_drop"
                    if detail["later_migration_drop_candidates"]
                    else "function_missing_from_live_catalog"
                )
            else:
                detail["classification"] = "overload_or_source_ambiguity"
            live_details.append(detail)

        live_status_counts = Counter(item["status"] for item in live_details)
        live_classification_counts = Counter(item["classification"] for item in live_details)
        search_path_distribution: Counter = Counter()
        functions_missing_search_path: list[str] = []
        live_function_overloads_exported = 0
        for name, entries in live_functions.items():
            for entry in entries:
                live_function_overloads_exported += 1
                settings = [line for line in entry["config"].splitlines() if line]
                search_paths = [setting.split("=", 1)[1] for setting in settings if setting.lower().startswith("search_path=")]
                if search_paths:
                    search_path_distribution[search_paths[-1]] += 1
                else:
                    functions_missing_search_path.append(name)
        live_function_config_comparison = {
            "function_overloads_exported": live_function_overloads_exported,
            "functions_with_search_path": sum(search_path_distribution.values()),
            "functions_missing_search_path": sorted(set(functions_missing_search_path)),
            "search_path_distribution": dict(sorted(search_path_distribution.items())),
        }
        live_function_comparison = {
            "historical_function_names": len(latest_historical_functions),
            "repository_function_names": len(latest_repository_functions),
            "live_function_names_exported": len(live_functions),
            "status_counts": dict(sorted(live_status_counts.items())),
            "classification_counts": dict(sorted(live_classification_counts.items())),
            "config_comparison": live_function_config_comparison,
            "details": live_details,
            "overload_signature_comparison": {
                "status": (
                    "resolved"
                    if overload_signature_details
                    and all(item["status"] == "resolved" for item in overload_signature_details)
                    else "review_required"
                ),
                "functions": overload_signature_details,
            },
        }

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
        "source": "supabase_migrations.schema_migrations.statements (all array elements)",
        "production_migration_rows": len(ledger),
        "repository_migration_files": len(files_by_version),
        "raw_byte_exact_matches": exact_count,
        "normalized_sql_matches": normalized_count,
        "same_function_object_sets_and_residual_sql": len(object_set_matches),
        "normalized_sql_differences": len(body_differences),
        "function_order_or_layout_candidates": object_set_matches,
        "missing_repository_files": missing_files,
        "filename_name_mismatches": filename_mismatches,
        "duplicate_repository_versions": sorted(set(duplicate_repo_versions)),
        "repository_only_migrations": repo_only,
        "unexpected_repository_only_migrations": unexpected_repo_only,
        "duplicate_production_names": duplicate_names,
        "unresolved_body_differences": body_differences,
        "known_incomplete_ledger_bodies": known_incomplete_bodies,
        "recovered_historical_migrations": recovered_migrations,
        "skipped_historical_migration_recovery": skipped_recoveries,
        "live_function_comparison": live_function_comparison,
        "structural_status": "fail" if structural_errors else "pass",
        "content_status": (
            "review_required" if body_differences
            else "known_exception" if known_incomplete_bodies
            else "order_layout_only" if object_set_matches
            else "normalized_match"
        ),
    }

    args.output.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    if args.diff_output:
        args.diff_output.write_text("".join(review_diff_parts), encoding="utf-8")
    if args.recovered_output_dir:
        print(f"Exported {len(recovered_migrations)} exact historical SQL bodies for review; skipped {len(skipped_recoveries)} incomplete ledger bodies.")
    print(
        "Migration ledger audit: "
        f"{len(ledger)} production rows; {len(files_by_version)} repository files; "
        f"{exact_count} byte-exact; {normalized_count} whole-file normalized matches; "
        f"{len(object_set_matches)} function-object-set matches; "
        f"{len(body_differences)} unresolved SQL differences; "
        f"live function comparison: {live_function_comparison['status_counts'] if live_function_comparison else 'not_run'}."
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

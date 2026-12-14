"""Prepare an independent release from committed Git blobs. Run from the project root."""

import argparse
import ast
import hashlib
import json
import os
import re
from pathlib import Path
import subprocess
import tempfile
import tomllib

import review_cache
from scan_release import MARKERS, build_rules, fingerprint, scan_file

POLICY = Path(".publish")
GROUPS = ("include", "exclude", "hold", "unknown")
SCHEMA = 1


def git(*args, data=None, env=None):
    return subprocess.run(["git", *args], input=data, stdout=subprocess.PIPE,
                          env=env, check=True).stdout


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def write_json(path, document):
    path.write_text(json.dumps(document, indent=2, ensure_ascii=True) + "\n", encoding="utf-8")


def classify(path, policy):
    if any(rule.fullmatch(path) for rule in policy["exclude"]):
        return "exclude"
    if path in policy["allow"]:
        return "include"
    for group in ("hold", "include"):
        if any(rule.fullmatch(path) for rule in policy[group]):
            return group
    return "unknown"


def committed_files(source):
    # Step 1: Inventory the selected commit, including files outside the release policy.
    entries = {}
    output = git("ls-tree", "-rz", source)
    for record in output.split(b"\0")[:-1]:
        metadata, raw_path = record.split(b"\t", 1)
        mode, kind, oid = metadata.decode("ascii").split()
        path = raw_path.decode("utf-8", errors="surrogateescape")
        entries[path] = (mode, kind, oid)
    return entries


def read_blobs(entries):
    # Step 2: Read only committed blob objects in one Git process. Gitlinks have no local blob.
    objects = dict.fromkeys(oid for _, kind, oid in entries.values() if kind == "blob")
    stream = git("cat-file", "--batch", data="".join(oid + "\n" for oid in objects).encode("ascii"))
    position = 0
    blobs = {}
    for oid in objects:
        end = stream.index(b"\n", position)
        actual, kind, size = stream[position:end].decode("ascii").split()
        if actual != oid or kind != "blob":
            raise ValueError(f"Unexpected Git object {actual}")
        start = end + 1
        position = start + int(size)
        if stream[position:position + 1] != b"\n":
            raise ValueError(f"Unexpected length for Git object {oid}")
        blobs[oid] = stream[start:position]
        position += 1
    return blobs


def scan_source(source, entries, blobs, policy, rules):
    findings = []
    files = []
    inventory = {group: [] for group in GROUPS}
    for path, (mode, kind, oid) in entries.items():
        scope = classify(path, policy)
        inventory[scope].append(path)
        blob = blobs.get(oid, b"")
        encoding, results = scan_file(path, blob, scope, mode, rules)
        files.append(dict(path=path, mode=mode, kind=kind, oid=oid, scope=scope,
                          size=len(blob) if kind == "blob" else None, encoding=encoding))
        findings.extend(results)
    # Bind a review to the committed inventory and actual findings, including current policy scopes.
    digest = fingerprint(source, files, findings)
    return dict(schema=SCHEMA, source=source, scan_digest=digest, files=files, findings=findings,
                opaque_files=[item for item in files if item["encoding"] != "utf-8"], **inventory)


def prepare_release(folder, entries, blobs, scan, policy):
    release = folder / "release"
    release.mkdir()
    issues = []
    edited = []
    modes = {}
    for name in sorted(set(scan["include"]) | {"README.md"}):
        path = Path(name)
        if path.is_absolute() or any(part in ("", ".", "..") for part in name.split("/")) \
                or any(c in name for c in "\\:") or any(0xDC80 <= ord(c) <= 0xDCFF for c in name):
            issues.append(f"Invalid release path: {name!r}")
            continue
        if name == "README.md":
            mode, blob = "100644", (POLICY / name).read_bytes()
        else:
            mode, kind, oid = entries[name]
            if mode not in ("100644", "100755") or kind != "blob":
                issues.append(f"Unsupported release entry: {name}")
                continue
            blob = blobs[oid]
        content = blob
        changes = policy["edits"].get(name, {})
        if changes:
            try:
                text = blob.decode("utf-8").replace("\r\n", "\n")
            except UnicodeDecodeError:
                issues.append(f"Unsupported encoding for edits: {name}")
                continue
            for before, after in changes.items():
                if not before or before not in text:
                    issues.append(f"Stale edit: {name}")
                    continue
                text = text.replace(before, after)
            content = text.encode("utf-8")
        if content != blob:
            edited.append(name)
        target = release / path
        try:
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("xb") as output:
                output.write(content)
        except OSError:
            issues.append(f"Cannot write release file: {name}")
            continue
        modes[name] = mode
    return release, modes, edited, issues


def verify_release(release, modes, rules):
    # Step 3: Read the actual release directory. Digest and commit the bytes checked here.
    findings = []
    issues = []
    records = []
    paths = set()
    digest = hashlib.sha256()
    for path in sorted(release.rglob("*"), key=lambda candidate: candidate.relative_to(release).as_posix()):
        name = path.relative_to(release).as_posix()
        if path.is_symlink() or getattr(path, "is_junction", lambda: False)():
            issues.append(f"Unexpected link in release: {name}")
            continue
        if path.is_dir():
            continue
        paths.add(name)
        if not path.is_file():
            issues.append(f"Unexpected entry in release: {name}")
            continue
        if name not in modes:
            issues.append(f"Unexpected file in release: {name}")
        mode = modes.get(name, "100644")
        blob = path.read_bytes()
        encoding, results = scan_file(name, blob, "include", mode, rules)
        findings.extend(results)
        if encoding == "utf-8":
            try:
                validate_syntax(name, blob.decode("utf-8-sig"))
            except (SyntaxError, ValueError):
                issues.append(f"Invalid release file syntax: {name}")
        records.append((name, mode, blob))
        digest.update(f"{mode} {name}\0".encode("utf-8"))
        digest.update(hashlib.sha256(blob).digest())
    for name in sorted(set(modes) - paths):
        issues.append(f"Missing release file: {name}")
    return records, digest.hexdigest(), findings, issues


def validate_syntax(path, text):
    if path.endswith(".py"):
        ast.parse(text, filename=path)
    elif path.endswith(".toml"):
        tomllib.loads(text)
    elif path.endswith((".json", ".ipynb")):
        json.loads(text)


def validate_reviews(scan, review_files, final_findings, tree, edited):
    """Require one disposition for every item and verify it against the rebuilt release."""
    findings = {item["id"]: item for item in scan["findings"]}
    final = {item["id"]: item for item in final_findings}
    decisions = {
        identifier: dict(id=identifier, action="exclude", reason="Confirmed directory exclusion",
                         origin="inherited")
        for identifier in scan.get("inherited_ids", [])
    }
    decisions.update({item["id"]: item for item in scan["cached_decisions"]})
    covered = set()
    cached = scan.get("cached_final", {})
    if cached.get("tree") != tree:
        cached = {}
    final_decisions = {item["id"]: item for item in cached.get("decisions", [])}
    observations = list(cached.get("observations", []))
    issues = []
    for path in review_files:
        try:
            review = read_json(path)
            if not isinstance(review, dict) or review.get("source") != scan["source"] \
                    or review.get("scan_digest") != scan["scan_digest"]:
                raise ValueError("Review does not match the source scan")
            if not isinstance(review.get("decisions"), list):
                raise ValueError("Missing decisions array")
        except (OSError, ValueError) as error:
            issues.append(f"Invalid review {path}: {error}")
            continue
        paths = review.get("reviewed_paths", [])
        if not isinstance(paths, list) or not all(isinstance(name, str) for name in paths):
            issues.append(f"Invalid reviewed paths in {path}")
            continue
        covered.update(paths)
        for decision in review["decisions"]:
            if not isinstance(decision, dict) or not isinstance(decision.get("id"), str):
                issues.append(f"Invalid decision in {path}")
                continue
            identifier = decision["id"]
            result = findings.get(identifier)
            if result is None or identifier in decisions:
                issues.append(f"Unknown or duplicate decision {identifier} in {path}")
                continue
            action = decision.get("action")
            reason = decision.get("reason")
            valid_action = (
                (action == "exclude" and result["scope"] in {"exclude", "hold"})
                or (action == "clean" and result["scope"] == "include" and identifier not in final)
                or (action == "keep" and result["scope"] == "include" and result["allow_keep"])
            )
            if not valid_action or not isinstance(reason, str) or not reason.strip():
                issues.append(f"Unresolved finding {identifier} at {result['path']} [{result['location']}]")
                continue
            decisions[identifier] = {"id": identifier, "action": action, "reason": reason}
        extra = review.get("observations", [])
        if not isinstance(extra, list):
            issues.append(f"Invalid observations in {path}")
            extra = []
        for observation in extra:
            if not isinstance(observation, dict):
                issues.append(f"Invalid observation in {path}")
                continue
            name = observation.get("path")
            action = observation.get("action")
            reason = observation.get("reason")
            proven = isinstance(name, str) and (
                (action == "exclude" and (name in scan["exclude"] or name in scan["hold"]))
                or (action == "clean" and name in edited and review.get("tree") == tree)
                or (action == "keep" and name in scan["include"] and review.get("tree") == tree)
            )
            if not proven or not isinstance(reason, str) or not reason.strip():
                issues.append(f"Unresolved reviewer observation in {path}: {name!r}")
                continue
            observations.append({"path": name, "action": action, "reason": reason})
        extra = review.get("final_decisions", [])
        if not isinstance(extra, list) or (extra and review.get("tree") != tree):
            issues.append(f"Final review does not match the actual release tree: {path}")
            continue
        for decision in extra:
            if not isinstance(decision, dict) or not isinstance(decision.get("id"), str):
                issues.append(f"Invalid final decision in {path}")
                continue
            identifier = decision["id"]
            result = final.get(identifier)
            reason = decision.get("reason")
            if not result or identifier in final_decisions or not result["allow_keep"] \
                    or decision.get("action") != "keep" or not isinstance(reason, str) or not reason.strip():
                issues.append(f"Invalid final decision {identifier} in {path}")
                continue
            final_decisions[identifier] = {"id": identifier, "action": "keep", "reason": reason}
    outstanding = set(scan["review_reasons"]) - covered
    if outstanding:
        issues.append(f"{len(outstanding)} paths need review, including paths without findings")
    missing = set(findings) - set(decisions)
    if missing:
        issues.append(f"{len(missing)} source findings need a valid decision")
    approved = {identifier for identifier, decision in decisions.items() if decision["action"] == "keep"}
    approved.update(final_decisions)
    blocked = sorted(set(final) - approved)
    if blocked:
        issues.append(f"{len(blocked)} findings remain in the actual release")
    return dict(decisions=list(decisions.values()), final_decisions=list(final_decisions.values()),
                observations=observations, missing_decisions=sorted(missing), blocked_final=blocked), issues


BASELINE = POLICY / "exclusions.local.json"


def confirm_exclusions(scan, policy, audit_path):
    """Record explicit directory approvals only after a successful full review."""
    audit = read_json(audit_path)
    expected = {item["id"] for item in scan["findings"]}
    if (audit.get("source_scan_digest", audit.get("scan_digest")) != scan["scan_digest"] or audit.get("issues") != []
            or audit.get("inherited_paths") or audit.get("cached_paths") or not audit.get("tree")
            or {item["id"] for item in audit["decisions"]} != expected):
        raise ValueError("A successful full preview of this source is required")
    directories = policy["review"]["confirmed_exclusions"]
    for directory in directories:
        members = [item for item in scan["files"] if item["path"].startswith(directory + "/")]
        if not members or any(item["scope"] != "exclude" for item in members):
            raise ValueError(f"Directory is missing or not wholly excluded: {directory}")
    receipt = dict(source=scan["source"], scan_digest=scan["scan_digest"], directories=directories)
    with tempfile.NamedTemporaryFile(dir=POLICY, suffix=".local.json", mode="w",
                                     encoding="utf-8", delete=False) as output:
        json.dump(receipt, output, indent=2)
    Path(output.name).replace(BASELINE)


def plan_review(scan, policy, full):
    # Only explicit, still-excluded directory prefixes can bypass manual review.
    receipt = read_json(BASELINE) if not full and BASELINE.exists() else {}
    approved = set(policy.get("review", {}).get("confirmed_exclusions", []))
    directories = approved.intersection(receipt.get("directories", []))
    prefixes = tuple(directory + "/" for directory in directories)
    inherited = {path for path in scan["exclude"] if path.startswith(prefixes)}
    scan["inherited_paths"] = sorted(inherited)
    scan["inherited_ids"] = [item["id"] for item in scan["findings"] if item["path"] in inherited]
    if inherited:
        scan["baseline_source"] = receipt["source"]
        scan["scan_digest"] = fingerprint(scan["scan_digest"], scan["inherited_paths"], receipt)
    return dict(source=scan["source"], scan_digest=scan["scan_digest"],
                files=[item for item in scan["files"] if item["path"] not in inherited],
                findings=[item for item in scan["findings"] if item["path"] not in inherited])


def split_review(folder, scan, reviewer_count):
    # Step 4: Assign whole files, with root paths together, so a reviewer can see each path in context.
    shards = [([], []) for _ in range(reviewer_count)]
    buckets = [0] * reviewer_count
    findings_by_path = {}
    for item in scan["findings"]:
        findings_by_path.setdefault(item["path"], []).append(item["id"])
    for entry in scan["files"]:
        path = entry["path"]
        ids = findings_by_path.get(path, [])
        index = 0 if "/" not in path else min(range(reviewer_count), key=buckets.__getitem__)
        shards[index][0].append(path)
        shards[index][1].extend(ids)
        buckets[index] += 1 + len(ids)
    for index, (paths, ids) in enumerate(shards, 1):
        write_json(folder / f"review.{index}.json", {
            "source": scan["source"], "scan_digest": scan["scan_digest"], "paths": paths, "reviewed_paths": [],
            "decisions": [{"id": identifier, "action": "unresolved", "reason": ""} for identifier in ids],
        })


def publish(folder, source, tree, records, policy, args):
    # Step 5: Advance only the independent branch, using the scan-verified bytes and modes.
    branch = policy["branch"]
    if branch != "publish" or args.tree != tree or not args.message or MARKERS.search(args.message):
        raise ValueError("Check the branch, reviewed tree and release message")
    ref = "refs/heads/" + branch
    if f"branch {ref}" in git("worktree", "list", "--porcelain").decode().splitlines():
        raise ValueError("Release branch is checked out")
    parent = git("for-each-ref", "--format=%(objectname)", ref).decode().strip()
    parents = []
    if parent:
        check = subprocess.run(["git", "merge-base", parent, source], stdout=subprocess.PIPE)
        if check.returncode != 1:
            raise ValueError("Cannot verify independent history")
        parents = ["-p", parent]
    env = dict(os.environ, GIT_INDEX_FILE=str((folder / "index").resolve()))
    lines = []
    for name, mode, content in records:
        oid = git("hash-object", "-w", "--stdin", data=content).decode("ascii").strip()
        lines.append(f"{mode} {oid}\t{name}\0")
    git("update-index", "-z", "--index-info", data="".join(lines).encode("utf-8"), env=env)
    git_tree = git("write-tree", env=env).decode("ascii").strip()
    if parent and git("rev-parse", parent + "^{tree}").decode().strip() == git_tree:
        print("Already published")
        return
    commit = git("commit-tree", git_tree, *parents, "-m", args.message).decode().strip()
    git("update-ref", ref, commit, parent or "0" * len(commit))
    print(commit)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["scan", "init", "preview", "commit"])
    parser.add_argument("--full", action="store_true")
    parser.add_argument("--seed-from", type=Path)
    parser.add_argument("--confirm-from", type=Path)
    parser.add_argument("--source", default="HEAD")
    parser.add_argument("--review", action="append", type=Path, default=[])
    parser.add_argument("--reviewers", type=int, choices=(3, 4, 5))
    parser.add_argument("--tree")
    parser.add_argument("--message")
    args = parser.parse_args()
    policy = read_json(POLICY / "config.json")
    for group in ("exclude", "hold", "include"):
        policy[group] = [re.compile(pattern) for pattern in policy[group]]
    rules = build_rules(policy)
    source = git("rev-parse", "--verify", "--end-of-options", args.source + "^{commit}").decode().strip()
    entries = committed_files(source)
    blobs = read_blobs(entries)
    scan = scan_source(source, entries, blobs, policy, rules)
    scan["source_scan_digest"] = scan["scan_digest"]
    if args.confirm_from:
        if args.mode != "scan":
            parser.error("--confirm-from requires scan")
        confirm_exclusions(scan, policy, args.confirm_from)
    pending = plan_review(scan, policy, args.full or args.mode == "init")
    legacy_digest = scan["scan_digest"]
    state = review_cache.plan(scan, pending, blobs, policy, args.full or args.mode == "init" or args.seed_from)
    print(f"Manual review: {len(pending['files'])} paths, {len(pending['findings'])} findings")
    folder = Path(tempfile.mkdtemp(prefix="run.local.", dir=POLICY))
    write_json(folder / "audit.json", scan)
    print(folder)
    print(f"Source {source}; {len(scan['files'])} files; {len(scan['findings'])} findings; "
          f"{len(scan['opaque_files'])} opaque or unsupported files.")
    if args.mode == "scan":
        count = len(pending["files"])
        defaults = policy.get("review", {})
        reviewers = args.reviewers or (defaults.get("reviewers_small", 3) if count <= 1_000
                                       else defaults.get("reviewers_medium", 4) if count <= 5_000
                                       else defaults.get("reviewers_large", 5))
        write_json(folder / "pending.json", pending)
        if count:
            if scan["cached_source"] and not args.reviewers:
                reviewers = min(reviewers, 1 + (count - 1) // 100)
            split_review(folder, pending, min(count, reviewers))
        else:
            print("No reviewer required. Verify the preview.")
        return

    release, modes, edited, issues = prepare_release(folder, entries, blobs, scan, policy)
    records, tree, final, final_issues = verify_release(release, modes, rules)
    if args.seed_from:
        # Migrate a trusted pre-cache review only if the original source and release match.
        prior = read_json(args.seed_from)
        if (args.mode != "preview" or args.review or prior.get("issues") != []
                or prior.get("scan_digest") != legacy_digest or prior.get("tree") != tree
                or prior.get("source") != source or prior.get("findings") != scan["findings"]):
            raise ValueError("Seed requires a matching, successful legacy preview")
        inherited = set(scan["inherited_ids"])
        prior["decisions"] = [d for d in prior["decisions"] if d["id"] not in inherited]
        prior.update(reviewed_paths=list(scan["review_reasons"]), scan_digest=scan["scan_digest"])
        write_json(folder / "migration.json", prior)
        args.review.append(folder / "migration.json")
    review, review_issues = validate_reviews(scan, args.review, final, tree, edited)
    issues.extend(final_issues + review_issues)
    scan.update(tree=tree, edited=edited, final_findings=final, issues=issues, **review)
    write_json(folder / "audit.json", scan)
    print(f"Release {tree}; {len(records)} files; {len(final)} final findings.")
    for issue in issues:
        print(issue)
    if issues:
        raise SystemExit(1)
    if args.mode in ("init", "preview"):
        review_cache.remember(state, scan)
    if args.mode == "commit":
        publish(folder, source, tree, records, policy, args)


if __name__ == "__main__":
    main()

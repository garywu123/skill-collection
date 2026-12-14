"""Reuse verified decisions and reopen consumers of changed Git blobs."""

import ast
from collections import defaultdict, deque
from fnmatch import fnmatchcase
import hashlib
import json
from pathlib import Path
import re
import tempfile

from scan_release import fingerprint

CACHE = Path(".publish/review.local.json")


def rules_digest():
    scripts = Path(__file__).parent
    inputs = [scripts / name for name in ("publish.py", "scan_release.py", "review_cache.py")]
    inputs.extend([CACHE.parent / "config.json", CACHE.parent / "README.md"])
    return fingerprint([hashlib.sha256(path.read_bytes()).hexdigest() for path in inputs])


def references(path, text):
    """Extract local imports, type references and file literals. Dynamic links use policy rules."""
    literal = r"[\w./-]+\.(?:sql|toml|yaml|json|csproj|csv|txt|py)\b"
    if path.endswith(".py"):
        try:
            nodes = ast.walk(ast.parse(text))
        except SyntaxError:
            yield from re.findall(literal, text)
            return
        for node in nodes:
            if isinstance(node, ast.ImportFrom) and node.module:
                yield node.module.replace(".", "/") + ".py"
            if isinstance(node, (ast.Import, ast.ImportFrom)):
                for alias in node.names:
                    yield alias.name.replace(".", "/") + ".py"
            if isinstance(node, ast.Constant) and isinstance(node.value, str):
                if re.fullmatch(literal, node.value):
                    yield node.value
        return
    if path.endswith(".csproj"):
        text = re.sub(r"<!--.*?-->", "", text, flags=re.S)
    if path.endswith(".toml"):
        text = re.sub(r"(?m)^\s*#.*$", "", text)
    if path.endswith(".cs"):
        text = re.sub(r"//[^\n]*|/\*.*?\*/", "", text, flags=re.S)
        for token in set(re.findall(r"\b[A-Z]\w+\b", text)):
            yield token + ".cs"
    if path.endswith(".sql"):
        text = re.sub(r"--[^\n]*|/\*.*?\*/", "", text, flags=re.S)
    yield from re.findall(literal, text.replace("\\", "/"))


def resolve(path, reference, names):
    candidates = names.get(Path(reference).name, set())
    if len(candidates) < 2:
        return candidates
    exact = {p for p in candidates if p.endswith("/" + reference)}
    if len(exact) == 1:
        return exact
    local = (Path(path).parent / reference).as_posix()
    if local in candidates:
        return {local}
    # Test and runtime trees can mirror the same report directory.
    folders = {part.replace("_", "-") for part in Path(path).parts}
    siblings = {p for p in candidates if Path(p).parent.name.replace("_", "-") in folders}
    return siblings or candidates


def consumers(files, blobs):
    names = defaultdict(set)
    for path in files:
        names[Path(path).name].add(path)
    edges = defaultdict(set)
    for path, item in files.items():
        if item["scope"] != "include" or item["encoding"] != "utf-8":
            continue
        text = blobs[item["oid"]].decode("utf-8-sig")
        for name in set(references(path, text)):
            targets = resolve(path, name, names)
            for target in targets - {path}:
                edges[target].add(path)
    return {path: sorted(paths) for path, paths in edges.items()}


def direct_checks(files, rules, reasons):
    # Packaging and validation checks consume the changed input without changing their own API.
    for pattern, dependents in rules.items():
        targets = {p for p in files if any(fnmatchcase(p, rule) for rule in dependents)}
        for path in list(reasons):
            if fnmatchcase(path, pattern):
                for target in sorted(targets):
                    reasons.setdefault(target, "check input " + path)


def load_cache(digest):
    if not CACHE.exists():
        return {}
    try:
        document = json.loads(CACHE.read_text(encoding="utf-8"))
        data = document["data"]
        if data["rules"] == digest and fingerprint(data) == document["checksum"]:
            return data
    except (KeyError, TypeError, ValueError, OSError):
        pass
    return {}


def plan(scan, pending, blobs, policy, full):
    # Step 1: Compare path, Git mode, scope and object ID against the last verified preview.
    digest = rules_digest()
    cache = {} if full else load_cache(digest)
    files = {item["path"]: item for item in pending["files"]}
    graph = consumers(files, blobs)
    for pattern, dependents in policy.get("dependencies", {}).items():
        targets = {p for p in files if any(fnmatchcase(p, rule) for rule in dependents)}
        for path in files:
            if fnmatchcase(path, pattern):
                graph[path] = sorted((set(graph.get(path, [])) | targets) - {path})
    previous = cache.get("files", {})
    reasons = {}
    for path, item in files.items():
        if item != previous.get(path):
            reasons[path] = "changed" if path in previous else "new"
    removed = set(previous) - set(files) - set(scan["inherited_paths"])
    for path in sorted(removed):
        reasons[path] = "deleted"
    # Step 2: Traverse both graphs, including links that disappeared with a deleted file.
    queue = deque(reasons)
    while queue:
        path = queue.popleft()
        dependents = set(graph.get(path, [])) | set(cache.get("graph", {}).get(path, []))
        for consumer in sorted(dependents):
            if consumer in files and consumer not in reasons:
                reasons[consumer] = "depends on " + path
                queue.append(consumer)

    direct_checks(files, policy.get("review_checks", {}), reasons)
    reused = [cache["decisions"][item["id"]] for item in pending["findings"]
              if item["path"] not in reasons]
    scan.update(review_reasons=reasons, cached_decisions=reused, cached_source=cache.get("source"),
                cached_paths=sorted(set(files) - set(reasons)))
    scan["scan_digest"] = fingerprint(scan["scan_digest"], digest, reasons, reused)
    if not reasons and cache:
        scan["cached_final"] = cache.get("final", {})
    pending.update(scan_digest=scan["scan_digest"], reasons=reasons)
    pending["files"] = [files.get(path) or dict(previous[path], scope="deleted") for path in reasons]
    pending["findings"] = [item for item in pending["findings"] if item["path"] in reasons]
    return dict(source=scan["source"], rules=digest, files=files, graph=graph)


def remember(state, scan):
    # Step 3: Replace the receipt only after the actual candidate has passed all checks.
    if state["rules"] != rules_digest():
        raise ValueError("Review inputs changed while building the preview")
    state["decisions"] = {item["id"]: item for item in scan["decisions"]}
    state["final"] = dict(tree=scan["tree"], decisions=scan["final_decisions"],
                          observations=scan["observations"])
    document = dict(data=state, checksum=fingerprint(state))
    with tempfile.NamedTemporaryFile(dir=CACHE.parent, suffix=".local.json", mode="w",
                                     encoding="utf-8", delete=False) as output:
        json.dump(document, output, sort_keys=True)
    Path(output.name).replace(CACHE)

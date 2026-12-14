"""Find release-review items and inventory opaque files without logging matched values."""

import hashlib
import json
from pathlib import PurePosixPath
import re

MARKERS = re.compile(
    r"codex|claude|chatgpt|openai|anthropic|copilot|gemini|cross-agent|stage-team|"
    r"co-authored-by|sub[- ]?agent|cursor ai|system prompt|\b(?:AI|LLMs?)\b", re.I
)
RULES = {
    "ai-reference": ("provenance", MARKERS),
    "private-instruction-path": (
        "development-instructions",
        re.compile(r"(^|[\\/])(?:AGENTS\.md|(?:CLAUDE|GEMINI)\.md|\.agents|\.claude|\.codex|\.cursor|\.publish)(?:$|[\\/])", re.I),
    ),
    "secret-material": (
        "secret",
        re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----|\b(?:AKIA|ASIA)[A-Z0-9]{16}\b|"
                   r"\b(?:gh[pousr]_[A-Za-z0-9_]{20,}|github_pat_[A-Za-z0-9_]{20,}|"
                   r"xox[baprs]-[A-Za-z0-9-]{12,}|sk-(?:proj-|ant-)?[A-Za-z0-9_-]{20,})\b"),
    ),
    "credential-assignment": (
        "sensitive-configuration",
        re.compile(r"""(?ix)\b(?:password|pwd|(?:api|access)[_\s-]?key|(?:client[_\s-]?)?secret|
                        secret[_\s-]?access[_\s-]?key|user[_\s-]?id|uid|account[_\s-]?id)
                        ["']?\s*[:=]\s*(?:["'][^"'\r\n]+["']|[^\s"',;:<>]{2,})"""),
    ),
    "environment-reference": (
        "sensitive-configuration",
        re.compile(r"\barn:(?:aws|aws-us-gov|aws-cn):[^\s\"'<>]+|"
                   r"\b[\w.-]+\.(?:rds|ec2|es|s3)[\w.-]*\.amazonaws\.com\b|"
                   r"\b(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2[0-9]|3[01]))\.\d{1,3}\.\d{1,3}\b|"
                   r"\b(?:Server|Data\s+Source|Initial\s+Catalog)\s*=\s*[^\s;]+", re.I),
    ),
    "identity-or-machine-path": (
        "sensitive-identifiers",
        re.compile(r"\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b|"
                   r"(?<!\w)[A-Z]:[\\/][\w .-]+[\\/]|(?<!\w)/(?:home|Users)/[\w.-]+|"
                   r"(?<![\\\w])\\\\[\w.-]+\\[\w.-]+", re.I),
    ),
}
BINARY_SUFFIXES = {
    ".7z", ".bin", ".bmp", ".class", ".db", ".dll", ".doc", ".docx", ".exe",
    ".gif", ".gz", ".ico", ".jar", ".jpeg", ".jpg", ".mov", ".mp3", ".mp4",
    ".npy", ".npz", ".parquet", ".pdf", ".png", ".pptx", ".pyc", ".rar",
    ".sqlite", ".tar", ".tif", ".tiff", ".webp", ".xlsx", ".zip",
}


def fingerprint(*parts):
    payload = json.dumps(parts, sort_keys=True, ensure_ascii=True, separators=(",", ":"))
    return hashlib.sha256(payload.encode("ascii")).hexdigest()


def text_format(path, blob):
    if PurePosixPath(path).suffix.lower() in BINARY_SUFFIXES:
        return None, "binary"
    # Honor a Unicode BOM before looking for the NUL bytes often found in SQL exports.
    for marker, codec in ((b"\xff\xfe\0\0", "utf-32"), (b"\0\0\xfe\xff", "utf-32"),
                          (b"\xff\xfe", "utf-16"), (b"\xfe\xff", "utf-16")):
        if blob.startswith(marker):
            try:
                return blob.decode(codec), codec
            except UnicodeDecodeError:
                return None, "unreadable"
    if b"\0" in blob or any(byte < 9 or 13 < byte < 32 for byte in blob):
        return None, "binary"
    try:
        return blob.decode("utf-8-sig"), "utf-8"
    except UnicodeDecodeError:
        return None, "unreadable"


def scan_file(path, blob, scope, mode, rules):
    findings = []

    def add(rule, category, location, evidence, message, allow_keep=False):
        findings.append({
            "id": fingerprint(path, rule, location, evidence),
            "path": path,
            "location": location,
            "category": category,
            "rule": rule,
            "scope": scope,
            "blocking": True,
            "allow_keep": allow_keep,
            "message": message,
        })

    def search(value, location):
        for rule, (category, pattern) in rules.items():
            matches = tuple(match.group() for match in pattern.finditer(value))
            if matches:
                add(rule, category, location, matches,
                    f"{len(matches)} matching value(s); inspect the source in context.",
                    allow_keep=rule not in {"secret-material"})

    def search_lines(value, prefix):
        for number, line in enumerate(value.splitlines(), 1):
            search(line, f"{prefix}{number}")

    def notebook(value, location):
        # JSON members hold decoded notebook content, including escaped configuration and paths.
        if isinstance(value, dict):
            for key, item in value.items():
                search(key, f"{location}/<key>")
                notebook(item, f"{location}/{key.replace('~', '~0').replace('/', '~1')}")
        elif isinstance(value, list):
            if all(isinstance(item, str) for item in value):
                search_lines("".join(value), f"{location}:line:")
            else:
                for index, item in enumerate(value):
                    notebook(item, f"{location}/{index}")
        elif isinstance(value, str):
            search_lines(value, f"{location}:line:")

    # Step 1: Check names and entry kinds even when no text can be read.
    search(path, "path")
    if scope == "unknown":
        add("unclassified", "release-scope", "path", path, "Classify this path before preparing the release.")
    if mode not in {"100644", "100755"}:
        add("unsupported-entry", "file-format", "path", mode, "Inspect or exclude this non-regular Git entry.")
        return "non-regular", findings

    # Step 2: Record opaque blobs so reviewers can inspect or exclude them explicitly.
    document, encoding = text_format(path, blob)
    if encoding != "utf-8":
        add("unsupported-encoding", "file-format", "file", hashlib.sha256(blob).hexdigest(),
            f"Review this {encoding} file. The release requires UTF-8 regular files.", allow_keep=False)
    if document is None:
        return encoding, findings

    # Step 3: Inspect notebook data by JSON location and other text by line.
    if path.lower().endswith(".ipynb"):
        try:
            parsed = json.loads(document)
            if not isinstance(parsed, dict) or not isinstance(parsed.get("cells"), list):
                raise ValueError("Invalid notebook cells")
            for index, cell in enumerate(parsed["cells"]):
                if not isinstance(cell, dict):
                    raise ValueError("Invalid notebook cell")
                for field in ("outputs", "execution_count", "attachments"):
                    if cell.get(field) not in (None, [], {}):
                        add("saved-notebook-data", "notebook", f"json:/cells/{index}/{field}", cell[field],
                            "Inspect saved notebook data and clear it before release.")
        except ValueError:
            add("invalid-notebook", "notebook", "file", hashlib.sha256(blob).hexdigest(),
                "Inspect unreadable notebook structure and repair or exclude it.")
            search_lines(document, "line:")
        else:
            notebook(parsed, "json:")
    else:
        search_lines(document, "line:")

    return encoding, findings


def build_rules(policy):
    rules = dict(RULES)
    for name, pattern in policy.get("scan_patterns", {}).items():
        if name in rules:
            raise ValueError(f"Scan pattern replaces a built-in rule: {name}")
        rules[name] = ("project-sensitive", re.compile(pattern))
    return rules

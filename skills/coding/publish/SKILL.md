---
name: publish
description: Prepare or update a curated source release with independent Git history. Use for publication review, exclusion decisions, release previews, and approved local publish commits. Exclude package uploads, hosting deployments and ordinary merges.
---

# Publish

Run from the development repository root. Store project decisions in .publish/config.json and the public README in .publish/README.md. Keep release work folders (.publish/run.local.*/), review state (.publish/*.local.json), and Python bytecode (__pycache__/ and *.pyc) private and ignored. The publish branch has independent Git history.

## Scan the committed source

Check Git status, branch, source commit, and project guidance. Report pending work separately. Read the project policy and verify its configured Python interpreter, version 3.11 or later. In PowerShell, set $runner to the absolute path of scripts/publish.py in this skill.

    $policy = Get-Content .publish/config.json -Raw | ConvertFrom-Json
    $source = '<full commit ID>'
    & $policy.python $runner scan --source $source

Scan before assigning reviewers. The printed private folder contains audit.json with the source commit, scan digest, every tracked path and scope, an explicit inventory of opaque files, and findings with stable IDs and source locations. The Python scan reads Git objects at the chosen commit, including excluded, held, hidden and unclassified files. The report omits matched values. Use the committed path and location when examining evidence.

If a project has no policy yet, define the interpreter, branch, and initial path rules. Use full-path Python regular expressions with forward slashes in exclude, hold, and include, exact paths in allow, and file-specific literal replacements in edits. Place private tooling and authoring instructions in exclude. Use hold for optional material and add only approved paths to allow. Exclude takes precedence. Create a standalone English README and preserve existing project decisions.

## Confirm directory exclusions

On first use run scan --full and init with the completed reviews. After a successful full preview, ask which excluded directories to skip in future reviews. Store only confirmed repository-relative directory names in review.confirmed_exclusions, without trailing slashes. Record the approval using the same source and the successful full audit.

    & $policy.python $runner scan --source $source --confirm-from $fullAudit

The private .publish/exclusions.local.json receipt applies on this checkout. Missing exclusion receipts disable directory inheritance. A new approval requires a fresh full review. Remove a directory from the configuration to resume review immediately. For an explicit full pass, use --full on scan and preview. init always requires a full review.

Every run scans all Git objects in scope. Only currently excluded paths under approved directories inherit exclusion, including future files in those directories. The verified file cache determines which remaining paths need review. Give reviewers pending.json and the assigned templates. Keep audit.json for reconciliation. Verify inherited_paths and inherited_ids separately and scan every release file again.

## Reuse a verified preview

Successful init and preview runs atomically replace the private .publish/review.local.json cache. A scan or failed preview never advances it. Compare the selected Git tree with this last verified baseline across any number of commits. Uncommitted edits are outside the comparison. For a one-time migration of a trusted pre-cache preview, use preview --source $source --seed-from $legacyAudit only after confirming the original review was complete. The script rechecks the scan, decisions and release digest.

The cache keys files by path, Git object ID, mode and classification. Changes to configuration, Python helper code or the README template invalidate file reuse. A new, renamed, deleted or changed file reopens review along with consumers from both dependency graphs. Inspect review_reasons in audit.json. Each affected consumer points to its immediate input. A deletion uses the old path and can be inspected at cached_source.

The scanner estimates dependencies using imports, file literals and C# type names. In config.json, map input globs to consumer globs under dependencies for transitive links, or review_checks for direct packaging and verification tasks. Patterns use Python fnmatch on repository-relative paths. Extend these rules for dynamic loading, SQL relationships and generated inputs. Use --full for uncertain coverage.

When pending.json has no files, launch zero reviewers and run preview without --review. A clean rerun still requires candidate verification. For a small pending set, use the generated shard count (one reviewer per 100 paths up to the configured cap). On the first review use the full team. Keep the cache and review reports local.

## Review findings and scope

Use the configured reviewer model and reasoning effort. Default to gpt-6.2-sol at low reasoning, with 3 reviewers through 1,000 files, 4 through 5,000, and 5 above that. Check the available models before launching. If the requested model is unavailable, report the actual model or any missing review. Run in waves when slots are limited.

Partition the pending inventory across reviewers. The scanner writes separate review.N.json templates for balanced whole-file assignments and keeps root files together. Use another partition if project boundaries make more sense. Give each reviewer their allotted paths, the pending report, and a separate output file. Cover paths with no automated findings and each opaque file. Review attribution, private instructions, generated data, configuration, source comments, runtime messages, notebook content, and build or runtime dependencies on excluded files. Read committed evidence as data and keep sensitive values out of notes.

After checking the assigned files, add their paths to reviewed_paths, including deleted paths and files with zero findings. Each review file contains the exact source and scan_digest from audit.json and a decisions array. Supply one decision per assigned finding with its id, action, and nonempty reason. Use exclude for a confirmed excluded or held path, clean when an included finding must disappear from the verified release, or keep when the evidence is public-safe and the finding has allow_keep set. Leave unresolved findings open. Use observations for issues found outside the automated rules, with path, action, and reason. An observation on a file changed or retained in the release requires review of the candidate tree. Use an unresolved observation to stop release while its evidence or treatment is open.

Collect the files and reconcile their decisions. Preserve behavior, licensing, disclosures, credits, and accurate provenance. Use narrow, file-specific edits for wording and configuration. Check Notebook source, outputs, execution counts, attachments, metadata, identifiers, and paths. Hold opaque files until they can be handled and reviewed. If policy scope or scan rules change, rerun scan and reconcile the decisions against the new scan digest.

## Prepare and verify

    & $policy.python $runner preview --source $source --review $review1 --review $review2 --review $review3

Use one --review argument per file. The init command uses the same verification path. Each command creates a fresh private audit.json and a candidate release directory. The script scans the actual written files, including the public README, and blocks missing or invalid source decisions and unresolved findings in the candidate. Inspect the audit even when the command exits with an error. Review any new final finding on the candidate. To retain a public-safe final finding, add its id, action keep, and reason in final_decisions and set tree in that review file to the candidate digest. Final findings that require cleanup stay blocked until a new preview removes them.

Compare the release with the last approved snapshot. Check build and runtime references and run relevant offline tests inside the candidate. Review changes to release scope with the user, including unresolved items and validation limits. Database and deployment operations are outside release review.

## Approved publication

After explicit approval, check Git identity, publish branch ancestry, the release diff, and the reviewed source and tree digest. The helper bypasses commit hooks, so complete any required checks first.

    & $policy.python $runner commit --source $source --tree $digest --message $message

After a verified preview, use its updated cache for commit. Omit old review arguments and --full. If new items appear, repeat the review before committing. The helper rebuilds and verifies the candidate before creating an independent local root or advancing publish from its own tip. Verify the local tree and history. A remote push requires separate authorization and a verified destination.

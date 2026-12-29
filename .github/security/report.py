"""Readable results for .github/workflows/security.yml. Exit code 1 means the job must fail.

report.py secrets <gitleaks.json>
report.py maven   <dependency-list.txt> <server.jar> <osv-scanner.json to write>
report.py osv     <osv.json> <expected source>...
report.py grype   <title> <grype.json>

A secret's value, the matching line and the author are never read out of the gitleaks report.
"""
import json
import os
import re
import sys
import zipfile

LEVELS = ["Critical", "High", "Medium", "Low", "Negligible", "Unknown"]
BLOCKING = {"Critical", "High"}


def emit(line=""):
    print(line)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as out:
            out.write(line + "\n")


def row(*cells):
    emit("| " + " | ".join(str(c).replace("|", "\\|").replace("\n", " ").replace("\r", " ") for c in cells) + " |")


def load(path):
    with open(path, encoding="utf-8") as source:
        return json.load(source)


def secrets(path):
    findings = load(path) or []
    emit("## Secrets in the git history")
    emit(f"{len(findings)} finding(s). Values are not shown.")
    if not findings:
        return 0
    emit()
    row("Rule", "File", "Line", "Commit", "Fingerprint (for gitleaksignore)")
    row(*["---"] * 5)
    for item in findings:
        row(item.get("RuleID"), item.get("File"), item.get("StartLine"),
            str(item.get("Commit", ""))[:12], item.get("Fingerprint"))
    emit()
    emit("A real secret must be revoked and replaced; deleting the file does not remove it from the history.")
    return 1


def maven(listing, jar, target):
    packages, files = [], set()
    with open(listing, encoding="utf-8") as source:
        for line in source:
            words = line.split()
            parts = words[0].split(":") if words else []
            if len(parts) not in (5, 6):
                continue
            group, artifact, version = parts[0], parts[1], parts[-2]
            classifier = "-" + parts[3] if len(parts) == 6 else ""
            files.add(f"{artifact}-{version}{classifier}.jar")
            packages.append({"package": {"name": f"{group}:{artifact}", "version": version, "ecosystem": "Maven"}})
    if not packages:
        print("No dependencies could be read from the Maven list.", file=sys.stderr)
        return 1
    with open(target, "w", encoding="utf-8") as out:
        json.dump({"results": [{"source": {}, "packages": packages}]}, out)
    with zipfile.ZipFile(jar) as archive:
        shipped = {os.path.basename(n) for n in archive.namelist()
                   if n.startswith("BOOT-INF/lib/") and n.endswith(".jar")}
    emit("## Server jar")
    emit(f"{len(shipped)} libraries in the jar, {len(packages)} in Maven's runtime list.")
    if shipped - files:
        emit("In the jar but not in the list (only Grype checks these): " + ", ".join(sorted(shipped - files)))
    return 0


def level(score):
    return "Critical" if score >= 9 else "High" if score >= 7 else "Medium" if score >= 4 else "Low" if score > 0 else "Unknown"


def rating(group, vulnerabilities):
    """The highest of the CVSS score and the advisory database's own word; a malicious package is Critical."""
    found = []
    if any(i.startswith("MAL-") for i in group.get("ids", [])):
        found.append("Critical")
    try:
        found.append(level(float(group.get("max_severity") or 0)))
    except ValueError:
        pass
    for item in vulnerabilities:
        word = str((item.get("database_specific") or {}).get("severity", "")).title()
        found.append("Medium" if word == "Moderate" else word)
    return min((f for f in found if f in LEVELS), key=LEVELS.index, default="Unknown")


def fixed_versions(vulnerabilities, name):
    versions = set()
    for item in vulnerabilities:
        for affected in item.get("affected", []):
            if (affected.get("package") or {}).get("name") != name:
                continue
            for span in affected.get("ranges", []):
                if span.get("type") != "GIT":
                    versions.update(e["fixed"] for e in span.get("events", []) if "fixed" in e)
    return ", ".join(sorted(versions)) or "none listed"


def table(title, findings, note):
    """findings: tuples (level, package, version, id, fixed, where)."""
    findings = sorted(set(findings), key=lambda f: (LEVELS.index(f[0]), f[1:]))
    counts = ", ".join(f"{sum(f[0] == name for f in findings)} {name}" for name in LEVELS
                       if any(f[0] == name for f in findings))
    emit(f"## {title}")
    emit(f"{note} {len(findings)} finding(s){': ' + counts if counts else ''}.")
    if findings:
        emit()
        row("Severity", "Package", "Version", "Advisory", "Fixed in", "Where")
        row(*["---"] * 6)
        for item in findings:
            row(*item)
    emit()
    return 1 if any(f[0] in BLOCKING for f in findings) else 0


def osv(path, *expected):
    results = load(path).get("results") or []
    findings, scanned = [], {}
    for result in results:
        where = result["source"]["path"].replace("\\", "/")
        where = next((e for e in expected if where.endswith(e)), where)
        scanned[where] = scanned.get(where, 0) + len(result.get("packages", []))
        for entry in result.get("packages", []):
            package = entry["package"]
            for group in entry.get("groups", []):
                matching = [v for v in entry.get("vulnerabilities", []) if v.get("id") in group.get("ids", [])]
                findings.append((rating(group, matching), package["name"], package["version"],
                                 " ".join(group.get("ids", [])), fixed_versions(matching, package["name"]), where))
    missing = [e for e in expected if not scanned.get(e)]
    status = table("OSV-Scanner", findings,
                   "Packages checked: " + ", ".join(f"{k} {v}" for k, v in sorted(scanned.items())) + ".")
    if missing:
        emit("Nothing was read from: " + ", ".join(missing))
        return 1
    return status


def grype(title, path):
    report = load(path)
    findings = []
    for match in report.get("matches") or []:
        vulnerability, artifact = match["vulnerability"], match["artifact"]
        severity = str(vulnerability.get("severity", "")).title()
        fix = vulnerability.get("fix") or {}
        findings.append((severity if severity in LEVELS else "Unknown", artifact["name"], artifact["version"],
                         vulnerability["id"], ", ".join(fix.get("versions") or []) or fix.get("state", "unknown"),
                         artifact.get("type", "")))
    return table(title, findings, f"Ignored by grype.yaml: {len(report.get('ignoredMatches') or [])}.")


if __name__ == "__main__":
    command, arguments = sys.argv[1], sys.argv[2:]
    sys.exit({"secrets": secrets, "maven": maven, "osv": osv, "grype": grype}[command](*arguments))

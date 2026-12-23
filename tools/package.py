"""Builds the release zip and its release notes.

    python tools/package.py

Writes dist/CrabReplay-<version>.zip and dist/release-notes.md. Prints `version=<version>` and the
changelog as plain text (for the Nexus Mods page), in the form GitHub Actions reads as step outputs.
The version comes from CrabReplay/Scripts/version.lua, the notes from that version's section of
CHANGELOG.md.
"""
import pathlib
import re
import sys
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
MOD = ROOT / "CrabReplay"
DIST = ROOT / "dist"


def read_version() -> str:
    text = (MOD / "Scripts" / "version.lua").read_text(encoding="utf-8")
    match = re.search(r'return\s+"(\d+\.\d+\.\d+)"', text)
    if not match:
        sys.exit('version.lua must contain: return "X.Y.Z"')
    return match.group(1)


def changes(version: str) -> str:
    """The version's section of CHANGELOG.md."""
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    match = re.search(rf"^## {re.escape(version)}\b.*?$(.*?)(?=^## |\Z)", changelog, re.M | re.S)
    if not match:
        sys.exit(f"CHANGELOG.md has no '## {version}' section - add one before releasing")
    return match.group(1).strip()


def plain_changes(version: str) -> str:
    """The same for Nexus Mods, which shows no Markdown: one line per change."""
    lines: list[str] = []
    for line in changes(version).splitlines():
        if line.startswith("- ") or not lines:
            lines.append(line.removeprefix("- ").strip())
        elif line.strip():
            lines[-1] += " " + line.strip()
    text = re.sub(r"\[([^\]]+)\]\([^)]*\)", r"\1", "\n".join(lines))
    return text.replace("**", "").replace("`", "")


def release_notes(version: str) -> str:
    install = ("**Install:** needs UE4SS 4.0.0. Unzip, then copy the `CrabReplay` folder into "
               "`Crab Champions/CrabChampions/Binaries/Win64/ue4ss/Mods/`.")
    return f"{changes(version)}\n\n{install}\n"


def main() -> None:
    version = read_version()
    notes = release_notes(version)
    DIST.mkdir(exist_ok=True)
    with zipfile.ZipFile(DIST / f"CrabReplay-{version}.zip", "w", zipfile.ZIP_DEFLATED) as zf:
        # (settings.txt is the player's own: in the zip it would undo theirs on an update)
        for path in sorted(p for p in MOD.rglob("*") if p.is_file() and p.name != "settings.txt"):
            zf.write(path, path.relative_to(ROOT).as_posix())
        for name in ("README.md", "CHANGELOG.md", "LICENSE"):
            zf.write(ROOT / name, name)
    (DIST / "release-notes.md").write_text(notes, encoding="utf-8")
    print(f"version={version}")
    print(f"changelog<<END_OF_CHANGELOG\n{plain_changes(version)}\nEND_OF_CHANGELOG")


if __name__ == "__main__":
    main()

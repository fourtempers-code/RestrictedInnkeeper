"""Build a Forever install ZIP from one local Git commit. No network access."""

import argparse
import re
import subprocess
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
FOLDER = "RestrictedGuildInnkeeper"
MANIFEST = f"{FOLDER}.toc"
RESOURCES = {"Media/GuildEmblem.tga", "Media/MinimapEmblem.tga", "LICENSES/Nedyar-MIT.txt"}
VERSION = r"(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)(?:-beta\.[1-9]\d*)?"


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])


def release_files(revision):
    commit = git("rev-parse", "--verify", "--end-of-options", f"{revision}^{{commit}}").decode().strip()
    prefix = f"addon/{FOLDER}/"
    files = {}
    for record in git("ls-tree", "-rz", commit, "--", prefix).split(b"\0"):
        if not record:
            continue
        meta, name = record.split(b"\t", 1)
        mode, kind, blob = meta.decode().split()
        if mode != "100644" or kind != "blob":
            raise ValueError("The addon tree must contain only regular files")
        relative = name.decode().removeprefix(prefix)
        files[relative] = git("cat-file", "blob", blob)
    toc = files[MANIFEST].decode("utf-8-sig")
    metadata = dict(re.findall(r"^## ([\w-]+): ([^\r\n]+)$", toc.replace("\r\n", "\n"), re.M))
    version = metadata.get("Version", "")
    if not re.fullmatch(VERSION, version):
        raise ValueError("Use a stable or -beta.N version in the TOC")
    if metadata.get("Interface") != "16001" or metadata.get("Title") != "RestrictedInnkeeper":
        raise ValueError("Unexpected Forever TOC interface or addon title")
    if metadata.get("SavedVariables") != "RestrictedCraftingDB":
        raise ValueError("Unexpected SavedVariables global")
    scripts = [line.strip() for line in toc.splitlines() if line.strip() and not line.startswith("#")]
    if len(scripts) != len(set(scripts)) or not all(re.fullmatch(r"[A-Za-z]+\.lua", name) for name in scripts):
        raise ValueError("The TOC must load each plain Lua source file at most once")
    if set(files) != {MANIFEST, *RESOURCES, *scripts}:
        raise ValueError("The addon tree and the release allowlist do not match")
    files["LICENSES/Restricted.md"] = git("show", f"{commit}:LICENSE.md")
    files["PRIVACY.md"] = git("show", f"{commit}:PRIVACY.md")
    return commit, version, {f"{FOLDER}/{name}": content for name, content in files.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision", help="An existing local Git revision or tag")
    parser.add_argument("output", type=Path, help="Directory for the install ZIP")
    args = parser.parse_args()
    commit, version, files = release_files(args.revision)
    args.output.mkdir(parents=True, exist_ok=True)
    destination = args.output / f"RestrictedInnkeeper-{version}-forever.zip"
    with ZipFile(destination, "x", compression=ZIP_DEFLATED) as archive:
        for name, data in sorted(files.items()):
            entry = ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(destination) as archive:
        if archive.testzip() or archive.namelist() != sorted(files):
            raise ValueError("ZIP validation failed")
        for name, data in files.items():
            if archive.read(name) != data:
                raise ValueError("A packaged file differs from the committed blob")
    print(f"{destination} from {commit} ({len(files)} files)")


if __name__ == "__main__":
    main()

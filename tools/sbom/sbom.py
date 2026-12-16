#!/usr/bin/env python3
"""Writes docs/sbom.cdx.json, the SBOM of the app (CycloneDX 1.6). Standard library only.

Usage: tools/sbom/sbom.py [--sdk 27.3]
Without --sdk the iOS SDK version comes from `xcrun --sdk iphoneos --show-sdk-version`.

The app has no third-party code. The SBOM lists the own modules, the two bundled fonts and the
Apple frameworks that the shipped targets import (found by scanning their Swift files).
Hashes of own modules: SHA-256 over the files that git tracks in the module's folder, sorted by
path, one line "<path>\\0<sha256 of the file>\\n" each. So every clone of a commit gives the same hash.
"""
import argparse, datetime, hashlib, json, os, re, subprocess, uuid

TOOL_VERSION = "1.0.0"
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "docs", "sbom.cdx.json")
REPO = "https://github.com/Diavolezza/CreepSmashIOS"
AUTHOR = {"name": "Gerhard Wanner"}
APPLE = {"name": "Apple Inc.", "url": ["https://www.apple.com"]}
APPLE_LICENSE = {"license": {"name": "Proprietary (Apple SDK and iOS license terms)",
                             "url": "https://www.apple.com/legal/sla/"}}

# Shipped targets: bom-ref, type, folder, description.
MODULES = [
    ("CreepSmashCore", "library", "CreepSmashCore/Sources/CreepSmashCore",
     "Game logic, maps and network protocol (local Swift package)"),
    ("CreepSmashMapArt", "library", "CreepSmashCore/Sources/CreepSmashMapArt",
     "Pictures of own maps with Core Graphics (local Swift package)"),
    ("MapPreview", "application", "MapPreview", "Quick Look preview extension for shared maps"),
    ("MapThumbnail", "application", "MapThumbnail", "Quick Look thumbnail extension for shared maps"),
]
APP = ("CreepSmash", "application", "CreepSmash", "Multiplayer tower defense for iPhone and iPad")
FONTS = [
    ("font:PressStart2P", "Press Start 2P", "CreepSmash/Fonts/PressStart2P-Regular.ttf",
     "Copyright 2012 The Press Start 2P Project Authors", "https://fonts.google.com/specimen/Press+Start+2P"),
    ("font:VT323", "VT323", "CreepSmash/Fonts/VT323-Regular.ttf",
     "Copyright 2011, The VT323 Project Authors", "https://fonts.google.com/specimen/VT323"),
]
NOT_APPLE = {"CreepSmashCore", "CreepSmashMapArt", "XCTest", "Testing", "PackageDescription"}


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], check=True, capture_output=True).stdout


def tracked(folder):
    return sorted(p for p in git("ls-files", "-z", "--", folder).decode().split("\0") if p)


def sha256_file(path):
    return hashlib.sha256(open(os.path.join(ROOT, path), "rb").read()).hexdigest()


def tree_hash(folder):
    h = hashlib.sha256()
    for p in tracked(folder):
        h.update(f"{p}\0{sha256_file(p)}\n".encode())
    return h.hexdigest()


def imports(folder):
    found = set()
    for p in tracked(folder):
        if p.endswith(".swift"):
            found |= set(re.findall(r"^\s*import\s+(\w+)", open(os.path.join(ROOT, p), encoding="utf-8").read(), re.M))
    return found - NOT_APPLE


def marketing_version():
    pbx = open(os.path.join(ROOT, "CreepSmash.xcodeproj", "project.pbxproj"), encoding="utf-8").read()
    return re.search(r"MARKETING_VERSION = ([\d.]+);", pbx).group(1)


def sdk_version(arg):
    if arg:
        return arg
    return subprocess.run(["xcrun", "--sdk", "iphoneos", "--show-sdk-version"],
                          check=True, capture_output=True, text=True).stdout.strip()


def own(ref, typ, folder, desc, version):
    return {"bom-ref": ref, "type": typ, "name": ref, "version": version, "description": desc,
            "supplier": AUTHOR, "licenses": [{"license": {"id": "MIT"}}],
            "purl": f"pkg:github/Diavolezza/CreepSmashIOS@{version}" + ("" if ref == "CreepSmash" else f"#{folder}"),
            "hashes": [{"alg": "SHA-256", "content": tree_hash(folder)}]}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sdk", help="iOS SDK version the app is built with, e.g. 27.3")
    sdk = sdk_version(ap.parse_args().sdk)
    version = marketing_version()

    uses = {ref: imports(folder) for ref, _, folder, _ in MODULES + [APP]}
    frameworks = sorted(set().union(*uses.values()), key=str.lower)

    comps = [own(ref, typ, folder, desc, version) for ref, typ, folder, desc in MODULES]
    for ref, name, path, copy, url in FONTS:
        comps.append({"bom-ref": ref, "type": "file", "name": name, "description": f"Font, bundled as {path}",
                      "supplier": {"name": name + " Project Authors"}, "copyright": copy,
                      "licenses": [{"license": {"id": "OFL-1.1"}}],
                      "hashes": [{"alg": "SHA-256", "content": sha256_file(path)}],
                      "externalReferences": [{"type": "website", "url": url}]})
    for f in frameworks:
        comps.append({"bom-ref": f"apple:{f}", "type": "framework", "name": f, "version": sdk,
                      "description": f"Apple system framework from the iOS {sdk} SDK; part of iOS (17.0 or later) "
                                     "on the device, not shipped with the app",
                      "supplier": APPLE, "scope": "required", "licenses": [APPLE_LICENSE],
                      "purl": f"pkg:generic/apple/{f}@{sdk}?type=ios-sdk",
                      "properties": [{"name": "creepsmash:version-meaning",
                                      "value": "iOS SDK version at build time; at run time the framework of the installed iOS is used"}]})

    deps = {"CreepSmash": ["CreepSmashCore", "CreepSmashMapArt", "MapPreview", "MapThumbnail",
                           "font:PressStart2P", "font:VT323"]}
    deps["CreepSmashMapArt"] = ["CreepSmashCore"]
    deps["MapPreview"] = ["CreepSmashCore", "CreepSmashMapArt"]
    deps["MapThumbnail"] = ["CreepSmashCore", "CreepSmashMapArt"]
    deps["CreepSmashCore"] = []
    for ref in uses:
        deps[ref] = deps[ref] + [f"apple:{f}" for f in sorted(uses[ref], key=str.lower)]
    dependencies = [{"ref": r, "dependsOn": d} for r, d in deps.items()]
    dependencies += [{"ref": c["bom-ref"], "dependsOn": []} for c in comps if c["type"] in ("file", "framework")]

    app = own(*APP, version)
    app["externalReferences"] = [{"type": "vcs", "url": REPO}]
    bom = {
        "bomFormat": "CycloneDX", "specVersion": "1.6",
        "serialNumber": f"urn:uuid:{uuid.uuid4()}", "version": 1,
        "metadata": {
            "timestamp": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "lifecycles": [{"phase": "build"}],
            "tools": {"components": [{"type": "application", "name": "CreepSmash sbom.py", "version": TOOL_VERSION,
                                      "supplier": AUTHOR, "description": "tools/sbom/sbom.py in the app repository",
                                      "externalReferences": [{"type": "vcs", "url": REPO + "/tree/main/tools/sbom"}]}]},
            "authors": [AUTHOR], "supplier": AUTHOR, "component": app,
            "properties": [
                {"name": "creepsmash:git-commit", "value": git("rev-parse", "HEAD").decode().strip()},
                {"name": "creepsmash:note", "value": "No third-party code: no remote Swift packages, CocoaPods, "
                 "Carthage or binary frameworks. Python scripts in tools/ (Pillow, numpy) generate assets at "
                 "development time and are not part of the app."}]},
        "components": comps,
        "dependencies": dependencies,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(bom, f, indent=2)
        f.write("\n")
    print(f"{OUT}: version {version}, iOS SDK {sdk}, {len(comps)} components")


if __name__ == "__main__":
    main()

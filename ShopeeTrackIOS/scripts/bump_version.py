#!/usr/bin/env python3
"""Bump app version/build across version.json, AppVersion.swift, Info.plist, project.yml, and project.pbxproj."""
import argparse
import datetime
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERSION_JSON = os.path.join(ROOT, "version.json")
APP_VERSION_SWIFT = os.path.join(ROOT, "ios", "ShopeeTrack", "Models", "AppVersion.swift")
INFO_PLIST = os.path.join(ROOT, "ios", "ShopeeTrack", "Info.plist")
PROJECT_YML = os.path.join(ROOT, "ios", "project.yml")
PBXPROJ = os.path.join(ROOT, "ios", "ShopeeTrack.xcodeproj", "project.pbxproj")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", help="Override marketing version (e.g. 1.0.1)")
    parser.add_argument("--build", type=int, help="Override build number (default: increment by 1)")
    parser.add_argument("--notes", help="Release notes for this update")
    args = parser.parse_args()

    data = {"version": "1.0.0", "build": 1, "updatedAt": "", "notes": ""}
    if os.path.exists(VERSION_JSON):
        with open(VERSION_JSON, "r", encoding="utf-8") as f:
            data.update(json.load(f))

    version = args.version or data["version"]
    build = args.build if args.build is not None else int(data.get("build", 1)) + 1
    notes = args.notes if args.notes is not None else data.get("notes", "Cập nhật tính năng & sửa lỗi mới nhất")
    now_iso = datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=7))).isoformat(timespec="seconds")

    data = {
        "version": version,
        "build": build,
        "updatedAt": now_iso,
        "notes": notes,
    }
    with open(VERSION_JSON, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")

    escaped_notes = notes.replace("\\", "\\\\").replace('"', '\\"')
    swift_src = f'''import Foundation

enum AppVersion {{
    static let version = "{version}"
    static let build = {build}
    static let updatedAt = "{now_iso}"
    static let notes = "{escaped_notes}"
}}
'''
    with open(APP_VERSION_SWIFT, "w", encoding="utf-8") as f:
        f.write(swift_src)

    # Sync Info.plist
    with open(INFO_PLIST, "r", encoding="utf-8") as f:
        plist = f.read()
    plist = re.sub(
        r"(<key>CFBundleShortVersionString</key>\s*<string>)[^<]+(</string>)",
        rf"\g<1>{version}\g<2>",
        plist,
    )
    plist = re.sub(
        r"(<key>CFBundleVersion</key>\s*<string>)[^<]+(</string>)",
        rf"\g<1>{build}\g<2>",
        plist,
    )
    with open(INFO_PLIST, "w", encoding="utf-8") as f:
        f.write(plist)

    # Sync project.yml
    with open(PROJECT_YML, "r", encoding="utf-8") as f:
        yml = f.read()
    yml = re.sub(r'(MARKETING_VERSION:\s*)"[^"]+"', rf'\g<1>"{version}"', yml)
    yml = re.sub(r'(CURRENT_PROJECT_VERSION:\s*)"[^"]+"', rf'\g<1>"{build}"', yml)
    with open(PROJECT_YML, "w", encoding="utf-8") as f:
        f.write(yml)

    # Sync project.pbxproj
    with open(PBXPROJ, "r", encoding="utf-8") as f:
        pbx = f.read()
    pbx = re.sub(r"(MARKETING_VERSION\s*=\s*)[^;]+;", rf"\g<1>{version};", pbx)
    pbx = re.sub(r"(CURRENT_PROJECT_VERSION\s*=\s*)[^;]+;", rf"\g<1>{build};", pbx)
    with open(PBXPROJ, "w", encoding="utf-8") as f:
        f.write(pbx)

    print(f"Bumped ShopeeTrack -> v{version} (Build {build}) at {now_iso}")


if __name__ == "__main__":
    main()

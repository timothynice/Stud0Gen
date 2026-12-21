#!/usr/bin/env python3
"""Build a fresh, signed UI review app with an isolated library and preferences."""
import argparse
import datetime
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import uuid


def build_review_app(launch=False):
    repository = Path(__file__).resolve().parent.parent
    # Wait for SwiftPM to finish before reading/copying its products.
    subprocess.run(["swift", "build", "-c", "debug"], cwd=repository,
                   check=True, stdout=sys.stderr)
    products = Path(subprocess.check_output(
        ["swift", "build", "-c", "debug", "--show-bin-path"],
        cwd=repository, text=True).strip())
    output = repository / "output" / "review"
    output.mkdir(parents=True, exist_ok=True)
    session = Path(tempfile.mkdtemp(prefix="session-", dir=output))
    app = session / "Stud0Gen Review.app"
    identifier = "com.timothynice.stud0gen.review." + uuid.uuid4().hex
    library = session / "library"
    try:
        macos = app / "Contents" / "MacOS"
        macos.mkdir(parents=True)
        for product in ["Stud0Gen", "Stud0GenControl"]:
            shutil.copy2(products / product, macos / product)
        # Copies, never live resource symlinks: subsequent source edits cannot
        # invalidate this bundle's resource seal.
        shutil.copytree(repository / "Resources", app / "Contents" / "Resources")
        info = {
            "CFBundleName": "Stud0Gen Review",
            "CFBundleDisplayName": "Stud0Gen Review",
            "CFBundleIdentifier": identifier,
            "CFBundleExecutable": "Stud0Gen",
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "2.1.0",
            "CFBundleVersion": datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d%H%M%S"),
            "LSMinimumSystemVersion": "14.0",
            "NSHighResolutionCapable": True,
            "NSRemovableVolumesUsageDescription": "Read locally selected model files for this isolated review.",
            "LSEnvironment": {"STUD0GEN_LIBRARY": str(library), **{key: os.environ[key] for key in ["STUD0GEN_METADATA_ROOT"] if key in os.environ}},
        }
        with (app / "Contents" / "Info.plist").open("wb") as handle:
            plistlib.dump(info, handle)
        # Sign only after the bundle is complete. Every build has a fresh path:
        # no executable or resource is replaced in a running/cached review app.
        subprocess.run(["codesign", "--force", "--sign", "-",
                        str(macos / "Stud0GenControl")], check=True)
        subprocess.run(["codesign", "--force", "--sign", "-", str(app)], check=True)
        subprocess.run(["codesign", "--verify", "--deep", "--strict",
                        "--verbose=2", str(app)], check=True)
        receipt = {"app": str(app), "library": str(library),
                   "bundleID": identifier, "signatureVerified": True,
                   "purpose": "isolated UI review; not a distributable release"}
        (session / "review-build.json").write_text(json.dumps(receipt, indent=2) + "\n")
        if launch:
            subprocess.run(["open", "-n", str(app)], check=True)
        return receipt
    except BaseException:
        # This unique session is task-owned. Existing apps/libraries are untouched.
        shutil.rmtree(session)
        raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--launch", action="store_true", help="Launch only after strict signature verification succeeds")
    args = parser.parse_args()
    print(json.dumps(build_review_app(args.launch), indent=2))

#!/usr/bin/env python3
"""Generate verified BSDIFF40 delta patches, upload GitHub Release assets,
and publish split-ABI release + patch metadata to Supabase.
"""

from __future__ import annotations

import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import tempfile
import urllib.error
import urllib.parse
import urllib.request

ABIS = ("arm64-v8a", "armeabi-v7a", "x86_64")


def sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest().lower()


def sb_request(url: str, key: str, method: str = "GET", payload: object | None = None) -> object:
    headers = {
        "User-Agent": "SKS-CI-Updater/1.0",
        "apikey": key,
        "Content-Type": "application/json",
        "Prefer": "return=representation,resolution=merge-duplicates",
    }
    if not key.startswith("sb_secret_"):
        headers["Authorization"] = f"Bearer {key}"
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=45) as resp:
        raw = resp.read().decode("utf-8")
        return json.loads(raw) if raw.strip() else None


def download_file(url: str, dest: pathlib.Path) -> bool:
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "SKS-CI-Patcher/1.0"})
        with urllib.request.urlopen(req, timeout=120) as resp, dest.open("wb") as out:
            shutil.copyfileobj(resp, out, 1024 * 512)
        return True
    except Exception as exc:  # noqa: BLE001
        print(f"::warning::Failed downloading prior APK {url}: {exc}")
        return False


def main() -> None:
    sb_url = os.environ["SUPABASE_URL"].rstrip("/")
    sb_key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    repo = os.environ["GITHUB_REPOSITORY"]
    version_name = os.environ["RELEASE_VERSION_NAME"]
    version_code = int(os.environ["RELEASE_VERSION_CODE"])
    release_notes = os.environ["RELEASE_NOTES"]
    is_mandatory = os.environ.get("RELEASE_MANDATORY", "true").lower() == "true"
    tag = f"v{version_name}"

    apk_dir = pathlib.Path("build/app/outputs/flutter-apk")
    dist_dir = pathlib.Path("dist")
    if dist_dir.exists():
        shutil.rmtree(dist_dir)
    dist_dir.mkdir(parents=True, exist_ok=True)

    staged_releases: list[dict] = []
    staged_patches: list[dict] = []

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = pathlib.Path(tmp)

        for abi in ABIS:
            src_apk = apk_dir / f"app-{abi}-release.apk"
            if not src_apk.exists():
                raise FileNotFoundError(f"Expected split APK missing: {src_apk}")

            new_sha = sha256_file(src_apk)
            new_size = src_apk.stat().st_size
            apk_asset_name = f"sks-management-v{version_name}-{abi}.apk"
            dist_apk = dist_dir / apk_asset_name
            shutil.copy2(src_apk, dist_apk)
            apk_url = f"https://github.com/{repo}/releases/download/{tag}/{apk_asset_name}"

            staged_releases.append(
                {
                    "platform": "android",
                    "abi": abi,
                    "version_code": version_code,
                    "version_name": version_name,
                    "apk_url": apk_url,
                    "sha256": new_sha,
                    "file_size_bytes": new_size,
                    "release_notes": release_notes,
                    "is_mandatory": is_mandatory,
                    "is_active": True,
                }
            )

            # Query recent previous active releases for this ABI + universal baseline
            q = (
                f"{sb_url}/rest/v1/app_releases"
                f"?platform=eq.android&is_active=eq.true"
                f"&abi=in.({urllib.parse.quote(abi)},universal)"
                f"&version_code=lt.{version_code}"
                f"&order=version_code.desc&limit=6"
            )
            prev_rows = sb_request(q, sb_key) or []
            seen_hashes: set[str] = set()
            candidates: list[dict] = []
            for row in prev_rows:
                psha = (row.get("sha256") or "").lower().strip()
                if not psha or psha in seen_hashes:
                    continue
                seen_hashes.add(psha)
                candidates.append(row)
                if len(candidates) >= 3:
                    break

            for prev in candidates:
                prev_vc = int(prev["version_code"])
                prev_abi = prev.get("abi") or "universal"
                prev_sha = prev["sha256"].lower().strip()
                prev_apk = tmp_dir / f"prev-{abi}-v{prev_vc}-{prev_abi}.apk"
                if not download_file(prev["apk_url"], prev_apk):
                    continue
                if sha256_file(prev_apk) != prev_sha:
                    print(f"::warning::Skipping corrupted prior asset for v{prev_vc} ({prev_abi})")
                    continue

                patch_name = f"patch-{abi}-v{prev_vc}-{prev_abi}-to-v{version_code}.bsdiff"
                patch_path = dist_dir / patch_name
                check_apk = tmp_dir / f"verify-{abi}-v{prev_vc}.apk"

                subprocess.run(["bsdiff", str(prev_apk), str(src_apk), str(patch_path)], check=True)
                patch_size = patch_path.stat().st_size

                # Skip delta upload if patch isn't meaningfully smaller than the split APK
                if patch_size >= int(new_size * 0.85):
                    print(f"Skipping {patch_name}: {patch_size} bytes >= 85% of split APK ({new_size} bytes)")
                    patch_path.unlink(missing_ok=True)
                    continue

                # Cryptographically verify lossless reconstruction before shipping
                subprocess.run(["bspatch", str(prev_apk), str(check_apk), str(patch_path)], check=True)
                if sha256_file(check_apk) != new_sha:
                    raise RuntimeError(f"Patch verification failed for {patch_name}")

                patch_sha = sha256_file(patch_path)
                print(
                    f"Verified delta patch {patch_name}: "
                    f"{patch_size / (1024 * 1024):.2f} MB vs {new_size / (1024 * 1024):.2f} MB APK"
                )
                staged_patches.append(
                    {
                        "abi": abi,
                        "from_version_code": prev_vc,
                        "from_apk_sha256": prev_sha,
                        "patch_url": f"https://github.com/{repo}/releases/download/{tag}/{patch_name}",
                        "patch_sha256": patch_sha,
                        "patch_size_bytes": patch_size,
                    }
                )

    # Create/update GitHub Release and upload all APK + verified .bsdiff assets
    assets = [str(p) for p in sorted(dist_dir.iterdir()) if p.is_file()]
    exists = subprocess.run(
        ["gh", "release", "view", tag, "--repo", repo],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    if exists.returncode == 0:
        subprocess.run(["gh", "release", "upload", tag, *assets, "--repo", repo, "--clobber"], check=True)
        subprocess.run(
            ["gh", "release", "edit", tag, "--repo", repo, "--title", f"SKS MANAGEMENT {tag}", "--notes", release_notes],
            check=True,
        )
    else:
        subprocess.run(
            ["gh", "release", "create", tag, *assets, "--repo", repo, "--title", f"SKS MANAGEMENT {tag}", "--notes", release_notes],
            check=True,
        )

    # Register releases in Supabase & link delta patches cleanly
    abi_to_release_id: dict[str, str] = {}
    for rel in staged_releases:
        res = sb_request(
            f"{sb_url}/rest/v1/app_releases?on_conflict=platform,abi,version_code",
            sb_key,
            method="POST",
            payload=rel,
        )
        abi_to_release_id[rel["abi"]] = res[0]["id"]

    for p in staged_patches:
        rel_id = abi_to_release_id[p["abi"]]
        sb_request(
            f"{sb_url}/rest/v1/app_release_patches?on_conflict=release_id,from_apk_sha256",
            sb_key,
            method="POST",
            payload={
                "release_id": rel_id,
                "abi": p["abi"],
                "from_version_code": p["from_version_code"],
                "from_apk_sha256": p["from_apk_sha256"],
                "patch_url": p["patch_url"],
                "patch_sha256": p["patch_sha256"],
                "patch_size_bytes": p["patch_size_bytes"],
            },
        )
    print(f"Published {len(staged_releases)} split APKs and {len(staged_patches)} verified delta patches for {tag}.")


if __name__ == "__main__":
    main()

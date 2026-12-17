"""Cloud Shell: python3 publish_backgrounds.py hallasan [--publish]
폴더 이름이 분류명이다. 새 JPEG는 새 파일명으로 추가한다. 기본은 로컬 미리보기.
"""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
import time
from pathlib import Path
from urllib.request import urlopen

BUCKET = "jeju-sai-dev-8a076-public-catalog/backgroundImages/"
PUBLIC = "https://storage.googleapis.com/" + BUCKET
STORAGE = "gs://" + BUCKET
INDEX = "v2/backgroundImages.json"


def upload(path, key, generation, mime):
    subprocess.run(["gcloud", "storage", "cp", "--predefined-acl=publicRead", str(path), STORAGE + key,
                    "--project=jeju-sai-dev-8a076", "--if-generation-match=" + generation,
                    "--content-type=" + mime, "--cache-control=public,max-age=300"], check=True)


def publish(folder, live):
    if not re.fullmatch("[a-z][a-zA-Z0-9_-]*", folder.name):
        raise ValueError("Invalid category")
    with urlopen(PUBLIC + INDEX + "?refresh=" + str(time.time_ns()), timeout=30) as response:
        groups = json.load(response)
        generation = response.headers["x-goog-generation"]
    if not groups or not all(isinstance(v, list) and all(isinstance(u, str) and u.startswith(PUBLIC)
                             for u in v) for v in groups.values()):
        raise ValueError("Unexpected manifest")
    urls = groups.setdefault(folder.name, [])
    files = sorted(folder.glob("*.jpg"))
    if not files:
        raise ValueError("No JPEG files")
    changed = False
    for path in files:
        if not re.fullmatch("[a-zA-Z0-9_-]+[.]jpg", path.name) or not path.read_bytes().startswith(b"\xff\xd8\xff"):
            raise ValueError(path.name)
        key = "v2/" + folder.name + "/" + path.name
        url = PUBLIC + key
        if live:
            if url not in urls:
                # 실패 후 재시도할 때도 기존 파일은 덮어쓰지 않는다.
                subprocess.run(["gcloud", "storage", "cp", "--predefined-acl=publicRead", "--no-clobber", "--content-type=image/jpeg",
                                "--project=jeju-sai-dev-8a076", str(path), STORAGE + key], check=True)
            with urlopen(url, timeout=30) as image:
                if image.headers.get_content_type() != "image/jpeg" or image.read() != path.read_bytes():
                    raise ValueError("Remote image mismatch: " + path.name)
        if url not in urls:
            urls.append(url)
            changed = True
        print(path.name, hashlib.sha256(path.read_bytes()).hexdigest()[:12])
    payload = (json.dumps(groups, ensure_ascii=False, indent=2) + "\n").encode()
    if live and changed:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "backgroundImages.json"
            path.write_bytes(payload)
            upload(path, INDEX, generation, "application/json")
        with urlopen(PUBLIC + INDEX + "?verify=" + generation, timeout=30) as response:
            if json.load(response) != groups:
                raise ValueError("Manifest verification failed")
    elif not live:
        Path("backgroundImages.preview.json").write_bytes(payload)
    print("VERIFIED" if live else "PREVIEW", len(groups), sum(map(len, groups.values())), folder.name, len(urls))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--publish", action="store_true")
    args = parser.parse_args()
    publish(args.folder, args.publish)

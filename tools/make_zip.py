"""Build the release zip: python -I tools/make_zip.py <addon dir> <zip file>

Entries are stored as "<addon folder>/<path>" with forward slashes, as the zip
format requires. (Windows PowerShell 5.1 Compress-Archive writes backslashes,
which CurseForge and non-Windows tools unpack as file names, not folders.)
"""
import os
import sys
import zipfile


def make_zip(src, dest):
    src = os.path.abspath(src)
    top = os.path.basename(src)
    count = 0
    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED) as z:
        for folder, dirs, files in os.walk(src):
            dirs.sort()
            for name in sorted(files):
                path = os.path.join(folder, name)
                rel = os.path.relpath(path, src).replace(os.sep, "/")
                z.write(path, top + "/" + rel)
                count += 1
    return count


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    n = make_zip(sys.argv[1], sys.argv[2])
    if n == 0:
        sys.exit("no files in " + sys.argv[1])
    print("%d files" % n)

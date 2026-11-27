"""Pack the pinned engine's Vulkan shader bytecode from an isolated first menu draw."""
import argparse
from pathlib import Path
import zipfile


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cache", type=Path, help="The fresh profile's shader_cache directory")
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    files = sorted(args.cache.glob("*/*/*.vulkan.cache"))
    if not files:
        parser.error("No Vulkan shader bytecode in the supplied directory")
    temporary = args.archive.with_suffix(".tmp")
    with zipfile.ZipFile(temporary, "w") as archive:
        for path in files:
            contents = path.read_bytes()
            if not contents.startswith(b"GDSC"):
                raise ValueError(f"Unexpected shader format in {path.name}")
            name = path.relative_to(args.cache).as_posix()
            info = zipfile.ZipInfo(name)
            info.compress_type = zipfile.ZIP_DEFLATED
            archive.writestr(info, contents)
    temporary.replace(args.archive)


if __name__ == "__main__":
    main()

from concurrent.futures import ThreadPoolExecutor
import gzip
import hashlib
import json
from pathlib import Path

import pytest

from bmt_backend.storage import LocalBlobStore, prepare_json


def test_ranked_input_compression_preserves_stored_identity_and_old_objects(tmp_path):
    replay = json.loads((Path(__file__).parent / "fixtures/verified_oval.json").read_text())["replay"]
    prepared = prepare_json(replay)
    store = LocalBlobStore(str(tmp_path))
    digest = store.put_json(prepared)
    previous = gzip.compress(prepared.body, compresslevel=3, mtime=0)
    assert digest == hashlib.sha256(prepared.body).hexdigest()
    assert store._path(digest).stat().st_size < len(previous)
    assert store.get_json(digest) == replay
    store._path(digest).write_bytes(previous)
    assert store.put_json(replay) == digest and store.get_json(digest) == replay


def test_atomic_deduplication_and_integrity(tmp_path):
    store = LocalBlobStore(str(tmp_path))
    with ThreadPoolExecutor(max_workers=8) as pool:
        digests = list(pool.map(lambda _: store.put_json({"immutable": [1, 2, 3]}), range(32)))
    assert len(set(digests)) == 1
    assert store.get_json(digests[0]) == {"immutable": [1, 2, 3]}
    store._path(digests[0]).write_bytes(b"corrupt")
    with pytest.raises(OSError):
        store.get_json(digests[0])
    with pytest.raises(OSError):
        store.put_json({"immutable": [1, 2, 3]})


@pytest.mark.parametrize("key", ["../private", "a" * 65, "A" * 64, "file:///secrets"])
def test_no_paths_from_client(tmp_path, key):
    with pytest.raises(ValueError):
        LocalBlobStore(str(tmp_path)).get_json(key)

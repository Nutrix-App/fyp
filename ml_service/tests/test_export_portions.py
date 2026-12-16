import json

from scripts.export_portions import OUT, build


def test_backend_portion_file_matches_reference_data():
    assert json.loads(OUT.read_text(encoding="utf-8")) == build()

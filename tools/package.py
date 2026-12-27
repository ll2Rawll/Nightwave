"""Build the scripts-only distribution, without storage or installer binaries."""
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile
root = Path(__file__).resolve().parents[1]
name = root / 'Nightwave-8.2.1-PC.zip'
with ZipFile(name, 'w', compression=ZIP_DEFLATED) as archive:
    for folder in ('scripts', 'licenses'):
        for file in sorted((root / folder).rglob('*')):
            path = file.relative_to(root)
            if file.is_file() and not any(part.startswith('.') for part in path.parts):
                archive.write(file,path.as_posix())
    for doc in ('README.md', 'AUDIT.md'):
        archive.write(root / doc,doc)
with ZipFile(name) as archive:
    assert archive.testzip() is None
    print(name.name, len(archive.namelist()), "files")

#!/usr/bin/env python3
"""Generate inert, numbered fixtures for the DosyaRontgen presentation."""

import io
from pathlib import Path
import stat
import struct
import sys
import zipfile

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from make_samples import DATE, axml, make_zip, pe_stub


OUTPUT = Path(__file__).resolve().parent / "dosyalar"
PERMISSIONS = (
    "android.permission.INTERNET",
    "android.permission.SEND_SMS",
    "android.permission.BIND_ACCESSIBILITY_SERVICE",
    "android.permission.REQUEST_INSTALL_PACKAGES",
)
OLE_HEADER = bytes.fromhex("D0CF11E0A1B11AE1")


def apk(permissions):
    return make_zip([
        ("AndroidManifest.xml", axml("com.example.presentation", list(permissions))),
        ("classes.dex", b""),
    ])


def path_metadata():
    """Place a path marker in the directory without an extractable member."""
    archive = bytearray(make_zip([("xx/marker.txt", b"")]))
    directory = archive.index(b"PK\x01\x02")
    struct.pack_into("<I", archive, directory + 42, len(archive))
    archive[directory + 46:directory + 48] = b".."
    return archive


def archive_warnings():
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        archive.writestr(zipfile.ZipInfo("locked.txt", DATE), b"")
        link = zipfile.ZipInfo("local-link", DATE)
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        archive.writestr(link, b"locked.txt")
        archive.writestr(zipfile.ZipInfo("invoice.pdf.exe", DATE), pe_stub())
    data = bytearray(buffer.getvalue())
    directory = data.index(b"PK\x01\x02")
    data[6] |= 1
    data[directory + 8] |= 1
    return data


def office(*members, macro_enabled=False):
    main_type = (
        "application/vnd.ms-word.document.macroEnabled.main+xml"
        if macro_enabled
        else "application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"
    )
    return make_zip([
        ("[Content_Types].xml",
         '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
         f'<Override PartName="/word/document.xml" ContentType="{main_type}"/></Types>'),
        ("word/document.xml",
         '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
         '<w:body/></w:document>'),
        *members,
    ])


def pdf(markers):
    """Write a blank PDF with inert lexical markers in a comment."""
    data = bytearray(b"%PDF-1.4\n% " + markers + b"\n")
    objects = (
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 200] /Resources << >> >>",
    )
    offsets = []
    for number, body in enumerate(objects, 1):
        offsets.append(len(data))
        data.extend(f"{number} 0 obj\n".encode() + body + b"\nendobj\n")
    xref = len(data)
    data.extend(b"xref\n0 4\n0000000000 65535 f \n")
    for offset in offsets:
        data.extend(f"{offset:010d} 00000 n \n".encode())
    data.extend(f"trailer\n<< /Size 4 /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode())
    return data


def main():
    # The OOXML relationship markers are XML comments and have no active target.
    relationships = (
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<!-- <Relationship Type="urn:demo/attachedTemplate" TargetMode="External" '
        'Target="https://example.invalid/template.dotm"/>'
        '<Relationship Type="urn:demo/externalLink" TargetMode="External" '
        'Target="https://example.invalid/reference"/> -->'
        '</Relationships>'
    )
    html = (
        b"<!doctype html><html><title>Presentation fixture</title><body>"
        b"Static scan demo"
        b'<!-- <svg><script>atob( | new Blob( | download="note.txt"</script></svg>'
        b'<meta http-equiv="refresh"> -->'
        b"</body></html>\n"
    )
    files = {
        "01-rapor.pdf": pe_stub(),
        "02-fatura.pdf.exe": pe_stub(),
        "03-March 25 \u202efdp.exe": pe_stub(),
        "04-kargo.pdf": apk(()),
        "05-izinler.apk": apk(PERMISSIONS),
        "06-oran.zip": make_zip([("zeros.bin", bytes(64 * 1024))]),
        "07-arsiv-yolu.zip": path_metadata(),
        "08-arsiv-uyarilari.zip": archive_warnings(),
        "09-makro.docm": office(("word/vbaProject.bin", OLE_HEADER), macro_enabled=True),
        "10-dis-kaynak.docx": office(
            ("word/_rels/settings.xml.rels", relationships),
            ("word/embeddings/object.bin", OLE_HEADER),
        ),
        "11-pdf-eylemleri.pdf": pdf(b"/OpenAction /JavaScript"),
        "12-pdf-ekleri.pdf": pdf(b"/EmbeddedFile /URI /Encrypt"),
        "13-etkin-icerik.html": html,
        "14-parmak-izi.txt": b"DosyaRontgen SHA-256 demo\n",
        "15-notlar.txt": b"Presentation notes\n",
    }
    OUTPUT.mkdir(exist_ok=True)
    for name, content in files.items():
        (OUTPUT / name).write_bytes(content)


if __name__ == "__main__":
    main()

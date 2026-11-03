#!/usr/bin/env python3
"""Generates the HARMLESS demo samples for DosyaRontgen into samples/out/.

Nothing here is malware. Each file only reproduces the *structure* a check looks
for (a path with "../", a PE header stub, a macro storage name, ...). None of the
files can run or do damage. Do NOT extract the zip samples with a tool that
honours "../" paths; list them (`unzip -l`) or open them with DosyaRontgen.

Usage:
    python3 samples/make_samples.py            # writes samples/out/*
    python3 samples/make_samples.py --eicar    # also writes eicar.com.txt (git-ignored; AV may flag it)

Note on the APK sample: a real APK needs a build toolchain, so `kargo.pdf` is a
tiny ZIP holding a hand-built binary AndroidManifest.xml (valid AXML), a stub
classes.dex header and nothing else. It is not installable. To test a real APK
run `flutter build apk --debug` and `dart run tool/demo.dart <path-to-apk>`.
"""
import base64
import io
import json
import os
import struct
import sys
import zipfile

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out")
DATE = (2026, 11, 3, 0, 0, 0)
manifest = {}


def put(name, data, expect, display=None):
    with open(os.path.join(OUT, name), "wb") as f:
        f.write(data)
    entry = {"expect": expect}
    if display is not None:
        entry["displayName"] = display
    manifest[name] = entry


def make_zip(entries, method=zipfile.ZIP_DEFLATED):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", method) as z:
        for name, data in entries:
            zi = zipfile.ZipInfo(name, DATE)
            zi.compress_type = method
            z.writestr(zi, data)
    return buf.getvalue()


def pe_stub():
    """DOS header + 'PE\\0\\0' signature; not a runnable program."""
    b = bytearray(256)
    b[0:2] = b"MZ"
    struct.pack_into("<I", b, 0x3C, 0x40)
    b[0x40:0x44] = b"PE\0\0"
    return bytes(b)


def axml(package, permissions):
    """Builds a minimal valid Android binary XML document (string pool + elements)."""
    strings = ["manifest", "package", "uses-permission", "name", package] + permissions
    pool_idx = {s: i for i, s in enumerate(strings)}
    sdata = b""
    offsets = []
    for s in strings:
        offsets.append(len(sdata))
        sdata += struct.pack("<H", len(s)) + s.encode("utf-16-le") + b"\0\0"
    while len(sdata) % 4:
        sdata += b"\0"
    hdr = 28
    strings_start = hdr + 4 * len(strings)
    pool = struct.pack("<HHIIIIII", 1, hdr, strings_start + len(sdata), len(strings), 0, 0, strings_start, 0)
    pool += b"".join(struct.pack("<I", o) for o in offsets) + sdata

    def start(tag, attr_name, value):
        size = 16 + 20 + 20
        return (struct.pack("<HHIII", 0x0102, 16, size, 1, 0xFFFFFFFF)
                + struct.pack("<IIHHHHHH", 0xFFFFFFFF, pool_idx[tag], 0x14, 0x14, 1, 0, 0, 0)
                + struct.pack("<IIIHBBI", 0xFFFFFFFF, pool_idx[attr_name], pool_idx[value], 8, 0, 3, pool_idx[value]))

    def end(tag):
        return struct.pack("<HHIIIII", 0x0103, 16, 24, 1, 0xFFFFFFFF, 0xFFFFFFFF, pool_idx[tag])

    body = pool + start("manifest", "package", package)
    for p in permissions:
        body += start("uses-permission", "name", p) + end("uses-permission")
    body += end("manifest")
    return struct.pack("<HHI", 0x0003, 8, 8 + len(body)) + body


def cfb_with_vba():
    """Minimal OLE2/CFB file whose directory holds Root/VBA/{dir,_VBA_PROJECT}. No macro code."""
    END, FREE, FATSECT = 0xFFFFFFFE, 0xFFFFFFFF, 0xFFFFFFFD
    hdr = bytearray(512)
    hdr[0:8] = bytes.fromhex("D0CF11E0A1B11AE1")
    struct.pack_into("<HHHHH", hdr, 0x18, 0x3E, 3, 0xFFFE, 9, 6)
    struct.pack_into("<I", hdr, 0x2C, 1)  # one FAT sector
    struct.pack_into("<I", hdr, 0x30, 1)  # first directory sector
    struct.pack_into("<I", hdr, 0x38, 4096)
    struct.pack_into("<I", hdr, 0x3C, END)
    struct.pack_into("<I", hdr, 0x44, END)
    for i in range(109):
        struct.pack_into("<I", hdr, 0x4C + 4 * i, FREE)
    struct.pack_into("<I", hdr, 0x4C, 0)  # FAT lives in sector 0
    fat = bytearray(b"\xff" * 512)
    struct.pack_into("<II", fat, 0, FATSECT, END)

    def entry(name, typ, left=FREE, right=FREE, child=FREE):
        e = bytearray(128)
        raw = name.encode("utf-16-le")
        e[0:len(raw)] = raw
        struct.pack_into("<H", e, 64, len(raw) + 2)
        e[66] = typ
        e[67] = 1
        struct.pack_into("<III", e, 68, left, right, child)
        struct.pack_into("<I", e, 116, END)
        return bytes(e)

    d = (entry("Root Entry", 5, child=1) + entry("VBA", 1, child=2)
         + entry("dir", 2, right=3) + entry("_VBA_PROJECT", 2))
    return bytes(hdr) + bytes(fat) + d


def main():
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f != ".gitkeep":
            os.remove(os.path.join(OUT, f))

    # Zip Slip + absolute path (never extract this file).
    put("fotolar-zipslip.zip", make_zip([("foto1.txt", b"hello"), ("../evil.txt", b"harmless marker"), ("/abs/evil2.txt", b"x")]), "kirmizi")

    # Macro-enabled docx: structure only (OLE magic in vbaProject.bin, remote template relationship).
    ct = ('<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
          '<Default Extension="bin" ContentType="application/vnd.ms-office.vbaProject"/>'
          '<Override PartName="/word/document.xml" ContentType="application/vnd.ms-word.document.macroEnabled.main+xml"/></Types>')
    rels = ('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
            '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/attachedTemplate" '
            'Target="http://example.invalid/t.dotm" TargetMode="External"/></Relationships>')
    put("fatura.docm", make_zip([
        ("[Content_Types].xml", ct), ("word/document.xml", '<w:document xmlns:w="x"/>'),
        ("word/vbaProject.bin", b"\xd0\xcf\x11\xe0\xa1\xb1\x1a\xe1" + b"\0" * 64),
        ("word/_rels/settings.xml.rels", rels)]), "kirmizi")

    # Same structure but no macro: a normal docx must stay quiet.
    ct2 = ('<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
           '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>')
    rels2 = ('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
             '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" '
             'Target="https://example.com/" TargetMode="External"/></Relationships>')
    put("temiz-belge.docx", make_zip([("[Content_Types].xml", ct2), ("word/document.xml", '<w:document xmlns:w="x"/>'),
                                      ("word/_rels/document.xml.rels", rels2)]), "bulunamadi")

    # PDF with OpenAction + JavaScript and an obfuscated name (J#61vaScript).
    put("kargo-bilgisi.pdf",
        b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R/OpenAction 4 0 R>>endobj\n"
        b"2 0 obj<</Type/Pages/Count 1/Kids[3 0 R]>>endobj\n"
        b"3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\n"
        b"4 0 obj<</S/JavaScript/J#61vaScript 1/JS(app.alert\\('demo'\\))>>endobj\n"
        b"trailer<</Root 1 0 R>>\n%%EOF\n", "kirmizi")
    put("temiz-rapor.pdf",
        b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Count 1/Kids[3 0 R]>>endobj\n"
        b"3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n", "bulunamadi")

    # Renamed APK: AXML manifest with a risky permission combination + a DEX header stub.
    perms = ["android.permission.INTERNET", "android.permission.SEND_SMS",
             "android.permission.BIND_ACCESSIBILITY_SERVICE", "android.permission.REQUEST_INSTALL_PACKAGES"]
    dex = b"dex\n035\0" + b"\0" * 104
    put("kargo.pdf", make_zip([("AndroidManifest.xml", axml("com.example.fakebank", perms)), ("classes.dex", dex)]), "kirmizi")

    # Windows executable stubs under misleading names.
    put("rapor.pdf", pe_stub(), "kirmizi")
    put("fatura.pdf.exe", pe_stub(), "kirmizi")
    put("rtlo-sample.bin", pe_stub(), "kirmizi", display="March 25 \u202excod.scr")
    put("padded-name.bin", pe_stub(), "dikkat", display="belge" + " " * 30 + ".exe")

    # HTML smuggling: a text payload assembled from base64 and offered as a download.
    payload = base64.b64encode(b"harmless demo text " * 20).decode()
    put("smuggle.html", (
        "<!doctype html><html><body><script>\n"
        "var d=atob('%s');var b=new Blob([d],{type:'application/octet-stream'});\n"
        "var a=document.createElement('a');a.href=URL.createObjectURL(b);a.download='setup.txt';a.click();\n"
        "</script></body></html>" % payload).encode(), "kirmizi")
    put("logo.svg", b'<svg xmlns="http://www.w3.org/2000/svg"><script>alert("demo")</script></svg>', "dikkat")

    # Legacy Office with a VBA storage.
    put("ole-makro.doc", cfb_with_vba(), "kirmizi")

    # Archive checks.
    put("bomba-demo.zip", make_zip([("sifirlar.bin", b"\0" * (8 << 20))]), "kirmizi")
    put("ekler.zip", make_zip([("notlar.txt", b"hi"), ("setup.exe", pe_stub())]), "dikkat")
    put("faturalar.zip", make_zip([("fatura.pdf.exe", pe_stub())]), "kirmizi")
    put("temiz.zip", make_zip([("a.txt", b"merhaba"), ("klasor/b.txt", b"dunya")]), "bulunamadi")
    enc = bytearray(make_zip([("gizli.txt", b"secret"), ("b.txt", b"x")], method=zipfile.ZIP_STORED))
    enc[6] |= 1  # first local header general-purpose flag, bit 0 = encrypted
    i = enc.find(b"PK\x01\x02")
    enc[i + 8] |= 1  # central directory flag of the first entry
    put("sifreli.zip", bytes(enc), "dikkat")

    # Disk image: ISO 9660 magic at 0x8001.
    iso = bytearray(0x8800)
    iso[0x8001:0x8006] = b"CD001"
    put("kurulum.iso", bytes(iso), "dikkat")

    # Honest files.
    put("merhaba.txt", b"Merhaba dunya\n", "bulunamadi")
    png = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")
    put("tatil.png", png, "bulunamadi")
    put("selfi.jpg", png, "dikkat")  # a PNG named .jpg

    with open(os.path.join(OUT, "_manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1, sort_keys=True)  # ensure_ascii keeps U+202E escaped
        f.write("\n")

    if "--eicar" in sys.argv:
        # Standard 68-byte antivirus test string. Git-ignored on purpose.
        eicar = r"X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*"
        with open(os.path.join(OUT, "eicar.com.txt"), "w") as f:
            f.write(eicar)
        print("wrote eicar.com.txt (your antivirus may flag it)")
    print("wrote", len(manifest), "samples to", OUT)


if __name__ == "__main__":
    main()

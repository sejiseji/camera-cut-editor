"""Catalog contract: every source UI literal and preset has five nonempty translations.
Machine schema fields and numeric formatting remain canonical in original code.
"""
from pathlib import Path
import json
import re
import unittest

ROOT=Path(__file__).resolve().parents[1]
LOCALES={"en","zh_CN","pt_BR","es","ru"}
JAPANESE=re.compile(r"[\u3040-\u30ff\u3400-\u9fff]")
QUOTED=re.compile(r'"(?:[^"\\]|\\.)*"')
FORMAT=re.compile(r"%(?:[0-9]+)?(?:\.[0-9]+)?[sdfx]")
EXCEPTIONS={"・","日本語","简体中文","Português BR","English","Español","Русский"}

def source_keys():
    result=set()
    paths=list((ROOT/"editor").glob("*.gd"))
    paths.extend(p for p in (ROOT/"examples/portable-demo/profile").glob("*.gd") if "Test" not in p.name)
    for path in paths:
        for literal in QUOTED.findall(path.read_text()):
            if JAPANESE.search(literal):
                try: key=json.loads(literal)
                except ValueError: continue
                if key not in EXCEPTIONS: result.add(key)
    registry=json.loads((ROOT/"editor/composition_presets.json").read_text())
    result.update(row["label"] for row in registry["presets"])
    return result

def catalog_errors(catalog):
    errors=[]
    for key in sorted(source_keys()):
        if key not in catalog:
            errors.append("missing key: "+key)
            continue
        row=catalog[key]
        if set(row)!=LOCALES:
            errors.append("locale set: "+key)
        for locale in LOCALES:
            translated=row.get(locale,"")
            if not isinstance(translated,str) or not translated.strip():
                errors.append("empty value: "+locale+" "+key)
            elif FORMAT.findall(key)!=FORMAT.findall(translated):
                errors.append("placeholder sequence: "+locale+" "+key)
    return errors

class LocalizationContract(unittest.TestCase):
    def setUp(self):self.catalog=json.loads((ROOT/"editor/locales.json").read_text())
    def test_every_source_message(self):
        self.assertEqual(catalog_errors(self.catalog),[])
        print("CATALOG",len(source_keys()),"source keys,",len(self.catalog),"rows")
    def test_missing_key_and_language_rejected(self):
        del self.catalog["カット新規"]
        self.catalog["カット読込"].pop("ru")
        errors=catalog_errors(self.catalog)
        self.assertTrue(any("missing key: カット新規" in e for e in errors))
        self.assertTrue(any("locale set: カット読込" in e for e in errors))
    def test_no_redistributed_font_files(self):
        suffixes={".ttf",".otf",".ttc",".woff",".woff2",".fnt",".bdf",".pcf",".fon",".dfont",".font"}
        for folder in ("editor","examples","runtime_kit","tools","tests"):
            self.assertEqual([str(p) for p in (ROOT/folder).rglob("*") if p.is_file() and p.suffix.lower() in suffixes],[])
    def test_format_loss_rejected(self):
        self.catalog["有効 %d / 棄却 %d"]["en"]="Valid %d"
        self.assertIn("placeholder sequence: en 有効 %d / 棄却 %d",catalog_errors(self.catalog))

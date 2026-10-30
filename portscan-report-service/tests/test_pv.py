import io
import os
import shutil
import pytest
from fastapi import HTTPException
from docxtpl import DocxTemplate
import pypdf

# Add parent directory to path
import sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from pv_fields import SPEC_KEYS, TEXT_KEYS, OPTIONAL_TEXT_KEYS
from pv import (
    build_context,
    render_docx,
    docx_to_pdf,
    safe_filename,
    storage_path,
    struck,
)
from scripts.make_dev_template import make_dev_template

@pytest.fixture(scope="session", autouse=True)
def ensure_dev_template():
    os.environ["ALLOW_DEV_TEMPLATE"] = "1"
    make_dev_template()


def test_vin_split():
    doc = DocxTemplate(os.path.join(os.path.dirname(__file__), "..", "templates", "pv_template.dev.docx"))
    f = {
        "vin": " KNAG3412BRA313749 ",
        "pv_number": "29/DJR/2026/ECV",
    }
    ctx = build_context(doc, f, {})
    assert ctx["vin"] == "KNAG3412BRA313749"
    assert ctx["vin_type_mines"] == "KNAG3412B"
    assert ctx["vin_section"] == "RA313749"


def test_blank_spec_and_optional_values_become_slashes():
    doc = DocxTemplate(os.path.join(os.path.dirname(__file__), "..", "templates", "pv_template.dev.docx"))
    f = {
        "vin": "KNAG3412BRA313749",
        "constructeur": "",  # Empty spec
        "places_debout": None,  # None spec
        "immatriculation": "",  # Empty optional
    }
    ctx = build_context(doc, f, {})
    assert ctx["constructeur"] == "//"
    assert ctx["places_debout"] == "//"
    assert ctx["immatriculation"] == "//"
    assert ctx["ptra"] == "//"


def test_mention_strike_combinations():
    # 1. Not transformed, Conforme (default)
    doc = DocxTemplate(os.path.join(os.path.dirname(__file__), "..", "templates", "pv_template.dev.docx"))
    f1 = {"a_subi_transformation": False, "conforme": True, "vin": "KNAG3412BRA313749"}
    ctx1 = build_context(doc, f1, {})
    # When a_subi is False, "A subis" should be struck
    assert "<w:strike/>" in ctx1["mention_a_subi"].xml
    assert "<w:strike/>" not in ctx1["mention_na_pas_subi"].xml
    # When conforme is True, "non conforme" should be struck
    assert "<w:strike/>" not in ctx1["mention_conforme"].xml
    assert "<w:strike/>" in ctx1["mention_non_conforme"].xml

    # 2. Transformed, Non-Conforme
    f2 = {"a_subi_transformation": True, "conforme": False, "vin": "KNAG3412BRA313749"}
    ctx2 = build_context(doc, f2, {})
    assert "<w:strike/>" not in ctx2["mention_a_subi"].xml
    assert "<w:strike/>" in ctx2["mention_na_pas_subi"].xml
    assert "<w:strike/>" in ctx2["mention_conforme"].xml
    assert "<w:strike/>" not in ctx2["mention_non_conforme"].xml


def test_storage_path_validation():
    company = "11111111-2222-3333-4444-555555555555"
    valid_path = f"{company}/inspections/photo_1.jpg"
    assert storage_path(valid_path, company) == valid_path

    # Public url
    url = f"https://myproj.supabase.co/storage/v1/object/public/inspection-photos/{company}/reserve/item.jpg?t=123"
    assert storage_path(url, company) == f"{company}/reserve/item.jpg"

    # Rejection: other company
    with pytest.raises(HTTPException) as exc_info:
        storage_path("other-company/photo.jpg", company)
    assert exc_info.value.status_code == 422

    # Rejection: path traversal
    with pytest.raises(HTTPException):
        storage_path(f"{company}/../secret.jpg", company)


def test_safe_filename():
    assert safe_filename("29/DJR/2026/ECV") == "29-DJR-2026-ECV"
    assert safe_filename('test "quote" * bad ?') == "test_quote_bad_"


def test_render_docx_with_xml_entities_and_multiline():
    f = {
        "pv_number": "29/DJR/2026/ECV",
        "pv_date": "30/10/2026",
        "lieu_expertise": "JIJEL",
        "ville_signature": "MEDEA",
        "owner_name": "SARL A&B <TEST> & FILS",
        "vin": "KNAG3412BRA313749",
        "couleur": "NOIRE",
        "etat_vehicule": "OCCASION",
        "commentaires": "Ligne 1 : avis favorable.\nLigne 2 : vérification complète.\nLigne 3 : OK.",
        "marque": "KIA",
        "type_commercial": "K5",
    }
    docx_bytes = render_docx(f, {})
    assert len(docx_bytes) > 1000
    # Make sure docxtpl rendered it cleanly into a valid docx
    doc = DocxTemplate(io.BytesIO(docx_bytes))
    assert doc is not None


@pytest.mark.skipif(shutil.which("soffice") is None, reason="LibreOffice (soffice) not installed")
def test_docx_to_pdf_produces_two_pages():
    f = {
        "pv_number": "29/DJR/2026/ECV",
        "pv_date": "30/10/2026",
        "lieu_expertise": "JIJEL",
        "ville_signature": "MEDEA",
        "owner_name": "PROPRIETAIRE TEST",
        "vin": "KNAG3412BRA313749",
        "couleur": "NOIRE",
        "etat_vehicule": "OCCASION",
        "commentaires": "Cas selon notre avis comportant éléments d'identification conforme.",
        "marque": "KIA",
        "type_commercial": "K5",
    }
    docx_bytes = render_docx(f, {})
    pdf_bytes = docx_to_pdf(docx_bytes)
    assert len(pdf_bytes) > 1000

    reader = pypdf.PdfReader(io.BytesIO(pdf_bytes))
    assert len(reader.pages) == 2

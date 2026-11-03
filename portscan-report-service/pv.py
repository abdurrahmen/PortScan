import hmac
import io
import os
import re
import subprocess
import tempfile
import threading
import urllib.parse
import uuid
from concurrent.futures import ThreadPoolExecutor
from docx.shared import Mm
from docxtpl import DocxTemplate, InlineImage, Listing, RichText
from fastapi import APIRouter, Header, HTTPException, Response
from pydantic import BaseModel, Field
from typing import Dict, Any, Optional
from PIL import Image, ImageOps
import pypdf

from deps import api_key, sb
from pv_fields import SPEC_KEYS, TEXT_KEYS, OPTIONAL_TEXT_KEYS, PHOTO_SLOTS

router = APIRouter()

HERE = os.path.dirname(os.path.abspath(__file__))
PHOTO_BUCKET = "inspection-photos"
PV_BUCKET = "pv-reports"

def _photo_box_mm():
    raw = os.getenv("PV_PHOTO_BOX_MM", "88x120")
    try:
        parts = raw.split("x")
        return float(parts[0]), float(parts[1])
    except Exception:
        return 88.0, 120.0

PHOTO_BOX_MM = _photo_box_mm()
MENTION_FONT = os.getenv("PV_MENTION_FONT", "Times New Roman")
MENTION_SIZE = int(os.getenv("PV_MENTION_SIZE", "20"))  # half-points (20 = 10 pt)
convert_lock = threading.Semaphore(1)


def template_path() -> str:
    real = os.getenv("PV_TEMPLATE_PATH") or os.path.join(HERE, "templates", "pv_template.docx")
    if os.path.exists(real):
        return real
    dev_tpl = os.path.join(HERE, "templates", "pv_template.dev.docx")
    if os.path.exists(dev_tpl):
        return dev_tpl
    raise HTTPException(503, "Modèle de PV non installé sur le serveur")


def safe_filename(name: str) -> str:
    name = name.replace("/", "-").replace("\\", "-")
    return re.sub(r"[^A-Za-z0-9._-]+", "_", name)


def struck(text: str, strike: bool) -> RichText:
    rt = RichText()
    rt.add(text, bold=True, strike=strike, font=MENTION_FONT, size=MENTION_SIZE)
    return rt


def storage_path(ref: str, company_id: str) -> str:
    marker = f"/storage/v1/object/public/{PHOTO_BUCKET}/"
    path = ref.split(marker, 1)[1] if marker in ref else ref
    path = urllib.parse.unquote(path.split("?", 1)[0]).lstrip("/")
    parts = path.split("/")
    if ".." in parts or not path.startswith(f"{company_id}/"):
        raise HTTPException(422, "Photo invalide : chemin hors entreprise ou illégal")
    return path


def prepare_photo(raw: bytes, rotation: int = 0):
    img = ImageOps.exif_transpose(Image.open(io.BytesIO(raw))).convert("RGB")
    if rotation % 360:
        # PIL rotates counter-clockwise; negative rotates clockwise
        img = img.rotate(-rotation, expand=True)
    img.thumbnail((1600, 1600))
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=85, optimize=True)
    buf.seek(0)
    return buf, img.size


def fit_mm(size, box=PHOTO_BOX_MM):
    w, h = size
    if w <= 0 or h <= 0:
        return Mm(10), Mm(10)
    k = min(box[0] / w, box[1] / h)
    return Mm(w * k), Mm(h * k)


def build_context(doc: DocxTemplate, f: dict, images: dict) -> dict:
    s = lambda k: ("" if f.get(k) is None else str(f[k]).strip())

    ctx = {k: (s(k) if s(k) != "" else "//") for k in SPEC_KEYS}
    ctx.update({k: s(k) for k in TEXT_KEYS})
    for k in OPTIONAL_TEXT_KEYS:
        ctx[k] = s(k) if s(k) != "" else "//"

    raw_vin = re.sub(r"\s+", "", s("vin")).upper()
    ctx["vin"] = raw_vin
    ctx["vin_type_mines"] = raw_vin[:9] if len(raw_vin) >= 9 else raw_vin
    ctx["vin_section"] = raw_vin[9:17] if len(raw_vin) >= 17 else ""

    a_subi = bool(f.get("a_subi_transformation", False))
    conforme = bool(f.get("conforme", True))

    ctx.update(
        commentaires=Listing(s("commentaires")),
        annee_production=s("annee_production") or ctx.get("annee_production", "//"),
        mention_a_subi=struck("A subis", not a_subi),
        mention_na_pas_subi=struck("n'a pas subi", a_subi),
        mention_conforme=struck("est conforme", not conforme),
        mention_non_conforme=struck("non conforme", conforme),
    )

    for slot in PHOTO_SLOTS:
        ctx[f"photo_{slot}"] = ""
        if slot in images and images[slot] is not None:
            buf, size = images[slot]
            w, h = fit_mm(size)
            ctx[f"photo_{slot}"] = InlineImage(doc, buf, width=w, height=h)

    return ctx


def render_docx(f: dict, images: dict) -> bytes:
    doc = DocxTemplate(template_path())
    ctx = build_context(doc, f, images)
    doc.render(ctx, autoescape=True)
    out = io.BytesIO()
    doc.save(out)
    return out.getvalue()


def docx_to_pdf(docx_bytes: bytes) -> bytes:
    with convert_lock, tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "pv.docx")
        with open(src, "wb") as f_out:
            f_out.write(docx_bytes)

        profile_dir = os.path.join(tmp, "profile")
        cmd = [
            "soffice",
            "--headless",
            "--norestore",
            "--nologo",
            "--nodefault",
            f"-env:UserInstallation=file://{profile_dir}",
            "--convert-to",
            "pdf",
            "--outdir",
            tmp,
            src,
        ]
        try:
            subprocess.run(
                cmd,
                check=True,
                timeout=60,
                capture_output=True,
                env={**os.environ, "HOME": tmp},
            )
        except subprocess.TimeoutExpired:
            raise HTTPException(504, "La conversion PDF a dépassé le délai")
        except subprocess.CalledProcessError as e:
            err = e.stderr.decode("utf-8", errors="replace") if e.stderr else ""
            raise HTTPException(500, f"Échec de la conversion PDF: {err}")

        out = os.path.join(tmp, "pv.pdf")
        if not os.path.exists(out):
            raise HTTPException(500, "Échec de la conversion PDF (fichier introuvable)")
        with open(out, "rb") as f_pdf:
            return f_pdf.read()


class PhotoSlotItem(BaseModel):
    path: Optional[str] = None
    rotation: int = 0


class GeneratePvRequest(BaseModel):
    member_id: str
    source_type: str
    source_id: str
    model_spec_id: Optional[str] = None
    format: str = "pdf"
    fields: Dict[str, Any]
    photos: Dict[str, Optional[PhotoSlotItem]] = Field(default_factory=dict)


def _validate_uuid(val: str, field_name: str) -> str:
    try:
        return str(uuid.UUID(val))
    except (ValueError, AttributeError, TypeError):
        raise HTTPException(422, f"ID invalide pour {field_name} : format UUID attendu")


@router.get("/pv-template-check")
def pv_template_check(x_api_key: Optional[str] = Header(None)):
    expected = api_key()
    if expected:
        if not x_api_key or not hmac.compare_digest(x_api_key, expected):
            raise HTTPException(401, "Clé API invalide ou absente")

    path = template_path()
    is_dev = "pv_template.dev.docx" in path
    doc = DocxTemplate(path)
    used_vars = set(doc.get_undeclared_template_variables())

    known_vars = set(SPEC_KEYS) | set(TEXT_KEYS) | set(OPTIONAL_TEXT_KEYS)
    known_vars.update({
        "vin", "vin_type_mines", "vin_section",
        "commentaires", "annee_production",
        "mention_a_subi", "mention_na_pas_subi", "mention_conforme", "mention_non_conforme",
    })
    for slot in PHOTO_SLOTS:
        known_vars.add(f"photo_{slot}")

    unknown_tags = sorted(list(used_vars - known_vars))
    missing_tags = sorted(list(known_vars - used_vars))

    return {
        "template": "dev" if is_dev else "real",
        "path": path,
        "unknown_tags": unknown_tags,
        "missing_tags": missing_tags,
    }


@router.post("/generate-pv")
def generate_pv(req: GeneratePvRequest, x_api_key: Optional[str] = Header(None)):
    # 1. Verify API Key
    expected = api_key()
    if expected:
        if not x_api_key or not hmac.compare_digest(x_api_key, expected):
            raise HTTPException(401, "Clé API invalide ou absente")

    # 2. Validate UUIDs
    member_id = _validate_uuid(req.member_id, "member_id")
    source_id = _validate_uuid(req.source_id, "source_id")
    model_spec_id = _validate_uuid(req.model_spec_id, "model_spec_id") if req.model_spec_id else None

    if req.source_type not in ("inspection", "reserve"):
        raise HTTPException(422, "source_type doit être 'inspection' ou 'reserve'")

    if req.format not in ("pdf", "docx"):
        raise HTTPException(422, "format doit être 'pdf' ou 'docx'")

    # 3. Boss check
    client = sb()
    try:
        member_res = client.from_("members").select("id, company_id, role, active").eq("id", member_id).maybe_single().execute()
    except Exception as e:
        raise HTTPException(500, f"Erreur lors de la vérification du membre: {str(e)}")

    member = member_res.data if member_res else None
    if not member or member.get("role") != "boss" or not member.get("active", False):
        raise HTTPException(403, "Action réservée au patron")

    company_id = member["company_id"]

    # 4. Same company check
    source_table = "inspections" if req.source_type == "inspection" else "reserve_inspections"
    try:
        source_res = client.from_(source_table).select("id, company_id").eq("id", source_id).maybe_single().execute()
    except Exception as e:
        raise HTTPException(500, f"Erreur lors du chargement de la source: {str(e)}")

    source = source_res.data if source_res else None
    if not source:
        raise HTTPException(404, f"Enregistrement source ({req.source_type}) introuvable")

    if source.get("company_id") != company_id:
        raise HTTPException(403, "L'enregistrement source n'appartient pas à la même entreprise")

    # 5. Validate required fields
    f = dict(req.fields)
    for req_field in ["pv_number", "pv_date", "lieu_expertise", "ville_signature", "owner_name", "vin", "couleur", "etat_vehicule"]:
        val = str(f.get(req_field, "")).strip()
        if not val:
            raise HTTPException(422, f"Le champ '{req_field}' est obligatoire")

    pv_number = str(f["pv_number"]).strip().upper()
    f["pv_number"] = pv_number
    if len(pv_number) > 40:
        raise HTTPException(422, "Le numéro de PV ne doit pas dépasser 40 caractères")

    clean_vin = re.sub(r"\s+", "", str(f["vin"])).upper()
    if not re.match(r"^[A-Z0-9]{17}$", clean_vin):
        raise HTTPException(422, "Le VIN doit comporter exactement 17 caractères alphanumériques")
    f["vin"] = clean_vin

    etat = str(f["etat_vehicule"]).strip().upper()
    if etat not in ("NEUF", "OCCASION"):
        raise HTTPException(422, "L'état du véhicule doit être 'NEUF' ou 'OCCASION'")
    f["etat_vehicule"] = etat

    # 6. Duplicate PV number check
    try:
        dup_query = (
            client.from_("pv_reports")
            .select("id, source_type, source_id")
            .eq("company_id", company_id)
            .eq("pv_number", pv_number)
            .maybe_single()
            .execute()
        )
        dup = dup_query.data if dup_query else None
        if dup:
            if dup.get("source_type") != req.source_type or dup.get("source_id") != source_id:
                raise HTTPException(409, "Ce numéro de PV existe déjà")
    except HTTPException:
        raise
    except Exception as e:
        err_msg = str(e)
        if "PGRST205" in err_msg or "pv_reports" in err_msg or "relation" in err_msg.lower():
            print(f"[PV WARNING] Table 'pv_reports' absente ou non synchronisée ({err_msg}). Vérification doublon ignorée.")
        else:
            raise HTTPException(500, f"Erreur vérification doublon PV: {str(e)}")

    # 7. Fetch Photos
    images = {}
    photo_tasks = []

    def fetch_slot(slot_name: str, item: Optional[PhotoSlotItem]):
        if not item or not item.path:
            return slot_name, None
        try:
            path = storage_path(item.path, company_id)
            data = client.storage.from_(PHOTO_BUCKET).download(path)
            buf, size = prepare_photo(data, item.rotation)
            return slot_name, (buf, size)
        except HTTPException as he:
            print(f"[PV WARNING] Photo {slot_name} invalide ({he.detail}), case laissée vierge.")
            return slot_name, None
        except Exception as e:
            print(f"[PV WARNING] Photo {slot_name} inaccessible ({str(e)}), case laissée vierge.")
            return slot_name, None

    with ThreadPoolExecutor(max_workers=4) as executor:
        futures = [
            executor.submit(fetch_slot, slot, req.photos.get(slot))
            for slot in PHOTO_SLOTS
        ]
        for fut in futures:
            slot_name, res = fut.result()
            if res is not None:
                images[slot_name] = res

    # 8. Render docx
    try:
        docx_bytes = render_docx(f, images)
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(500, f"Erreur lors de la génération Word: {str(e)}")

    # 9. Convert to PDF
    pdf_bytes = docx_to_pdf(docx_bytes)

    page_count = 2
    try:
        reader = pypdf.PdfReader(io.BytesIO(pdf_bytes))
        page_count = len(reader.pages)
    except Exception:
        pass

    # 10. Persist PDF + snapshot in pv_reports
    pv_id = str(uuid.uuid4())
    pdf_storage_path = f"{company_id}/{pv_id}.pdf"

    # Determine pv_id if existing record exists
    try:
        existing_pv = (
            client.from_("pv_reports")
            .select("id")
            .eq("company_id", company_id)
            .eq("source_type", req.source_type)
            .eq("source_id", source_id)
            .maybe_single()
            .execute()
        )
        if existing_pv and existing_pv.data:
            pv_id = existing_pv.data["id"]
            pdf_storage_path = f"{company_id}/{pv_id}.pdf"
    except Exception as e:
        print(f"[PV WARNING] Recherche pv_reports existant ignorée: {e}")

    try:
        client.storage.from_(PV_BUCKET).upload(
            pdf_storage_path,
            pdf_bytes,
            file_options={"content-type": "application/pdf", "upsert": "true"},
        )
    except Exception as e:
        print(f"[PV WARNING] Upload storage pv-reports ignoré: {e}")

    # Serialize photos config for snapshot
    photos_snapshot = {}
    for slot, item in req.photos.items():
        if item and item.path:
            photos_snapshot[slot] = {"path": item.path, "rotation": item.rotation}
        else:
            photos_snapshot[slot] = None

    pv_row = {
        "id": pv_id,
        "company_id": company_id,
        "source_type": req.source_type,
        "source_id": source_id,
        "vin": clean_vin,
        "pv_number": pv_number,
        "model_spec_id": model_spec_id,
        "fields": f,
        "photos": photos_snapshot,
        "pdf_path": pdf_storage_path,
        "generated_by": member_id,
    }

    try:
        client.from_("pv_reports").upsert(
            pv_row,
            on_conflict="company_id,source_type,source_id",
        ).execute()
    except Exception as e:
        err_msg = str(e).lower()
        if "unique" in err_msg or "pv_number" in err_msg:
            raise HTTPException(409, "Ce numéro de PV existe déjà")
        print(f"[PV WARNING] Upsert pv_reports ignoré: {e}")

    # 11. Respond
    clean_num = safe_filename(pv_number)
    if req.format == "docx":
        filename = f"PV_{clean_num}_{clean_vin}.docx"
        return Response(
            content=docx_bytes,
            media_type="application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            headers={
                "Content-Disposition": f'attachment; filename="{filename}"',
                "X-PV-Id": pv_id,
                "X-PV-Pages": str(page_count),
            },
        )
    else:
        filename = f"PV_{clean_num}_{clean_vin}.pdf"
        return Response(
            content=pdf_bytes,
            media_type="application/pdf",
            headers={
                "Content-Disposition": f'attachment; filename="{filename}"',
                "X-PV-Id": pv_id,
                "X-PV-Pages": str(page_count),
            },
        )

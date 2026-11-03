import os
import sys
import subprocess
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SERVICE_DIR = os.path.dirname(HERE)
sys.path.insert(0, SERVICE_DIR)

from docxtpl import DocxTemplate, InlineImage
from docx.shared import Mm
import pv
from pv_fields import SPEC_KEYS, TEXT_KEYS, OPTIONAL_TEXT_KEYS
SCRATCH_DIR = "/home/fuzz/.gemini/antigravity/brain/29e9783a-c043-4dcc-9395-188d851bc335/scratch"

# Exact data from the reference document Amine,MCE(1541).pdf
REF_DATA = {
    # Header & metadata
    "pv_number": "29/DJR/2026/ECV",
    "pv_date": "22/10/2026",
    "lieu_expertise": "JIJEL",
    "ville_signature": "MEDEA",
    "owner_name": "REFDI MEHDI",
    "documents_presentes": "BL-FACTURE-CARTE GRISE-CONTROLE TECHNIQUE",
    # Vehicle identification
    "constructeur": "KIA -KOREA DE SUD",
    "marque": "KIA",
    "genre": "VP",
    "type_commercial": "K5-G3412",
    "carrosserie": "CITO",
    "immatriculation": "100-8523",
    "date_mise_en_circulation": "20/03/2025",
    "kilometrage": "36923",
    "couleur": "NOIRE",
    "etat_vehicule": "OCCASION",
    "vin": "KNAG3412BRA313749",
    "vin_type_mines": "KNAG3412B",
    "vin_section": "RA313749",
    "puissance_cv": "10CV",
    "places_assises": "05",
    "places_debout": "//",
    "essieux_roues": "02",
    "roues_motrices": "AVANT",
    "longueur": "4.90",
    "largeur": "1.86",
    "hauteur": "1.44",
    "ptac": "1805",
    "ptra": "//",
    "charge_utile": "465",
    "moteur_type": "1.6TGI/180CH",
    "moteur_genre": "EN LIGNE",
    "nb_cylindres": "04",
    "cylindree": "1598CC",
    "carburant": "ESS",
    "alimentation": "INJECTION",
    "boite_vitesse": "BVA",
    "transmission": "CARDANT AVANT",
    "a_subi_transformation": False,
    "conforme": True,
    "sigle_constructeur": "ABSENCE DU SIGLE DU CONSTRUCTEUR.",
    "commentaires": (
        "Cas selon notre avis comportant éléments d'identification conforme, caractéristiques techniques "
        "concordantes avec véhicule en notant que ce cas est importé (- 3ans) avec documents spécifique a ce pays .;"
    ),
    "annee_production": "2024",
}

def main():
    template_file = os.path.join(SERVICE_DIR, "templates", "pv_template.docx")
    doc = DocxTemplate(template_file)

    # Use the 4 cropped photos from reference page 2 as test images!
    # q1: chassis, q2: exterior, q3: km, q4: plaque
    p2_img = Image.open(os.path.join(SCRATCH_DIR, "raw_page_2.jpeg"))
    w, h = p2_img.size

    q_chassis = p2_img.crop((int(0.08 * w), int(0.04 * h), int(0.48 * w), int(0.49 * h)))
    q_exterior = p2_img.crop((int(0.52 * w), int(0.04 * h), int(0.92 * w), int(0.49 * h)))
    q_km = p2_img.crop((int(0.08 * w), int(0.51 * h), int(0.48 * w), int(0.96 * h)))
    q_plaque = p2_img.crop((int(0.52 * w), int(0.51 * h), int(0.92 * w), int(0.96 * h)))

    images = {}
    for slot, crop_im in [("chassis", q_chassis), ("exterior", q_exterior), ("km", q_km), ("plaque", q_plaque)]:
        path = os.path.join(SCRATCH_DIR, f"test_slot_{slot}.jpg")
        crop_im.save(path, quality=90)
        with open(path, "rb") as f:
            images[slot] = pv.prepare_photo(f.read())

    # Render docx
    docx_bytes = pv.render_docx(REF_DATA, images)
    out_docx = os.path.join(SCRATCH_DIR, "generated_test.docx")
    with open(out_docx, "wb") as f:
        f.write(docx_bytes)
    print(f"Generated DOCX: {out_docx}")

    # Convert to PDF
    pdf_bytes = pv.docx_to_pdf(docx_bytes)
    out_pdf = os.path.join(SCRATCH_DIR, "generated_test.pdf")
    with open(out_pdf, "wb") as f:
        f.write(pdf_bytes)
    print(f"Generated PDF: {out_pdf}")

    # Convert PDF to images with pdftoppm
    out_prefix = os.path.join(SCRATCH_DIR, "gen_page")
    subprocess.run(["pdftoppm", "-png", "-r", "150", out_pdf, out_prefix], check=True)
    print(f"Rendered PDF pages to {out_prefix}-1.png, etc.")

if __name__ == "__main__":
    main()

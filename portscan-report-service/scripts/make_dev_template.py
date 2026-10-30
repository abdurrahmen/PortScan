"""Generate templates/pv_template.dev.docx using python-docx.

This dev template contains all variables required by the report service
to test rendering and conversion to PDF without needing the boss's actual
Word template.
"""

import os
from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT

HERE = os.path.dirname(os.path.abspath(__file__))
TEMPLATES_DIR = os.path.join(os.path.dirname(HERE), "templates")

def set_para_compact(p, before=0, after=2):
    p.paragraph_format.space_before = Pt(before)
    p.paragraph_format.space_after = Pt(after)
    p.paragraph_format.line_spacing = 1.05

def make_dev_template():
    os.makedirs(TEMPLATES_DIR, exist_ok=True)
    target = os.path.join(TEMPLATES_DIR, "pv_template.dev.docx")

    doc = Document()

    # Set margins
    for section in doc.sections:
        section.top_margin = Inches(0.35)
        section.bottom_margin = Inches(0.35)
        section.left_margin = Inches(0.45)
        section.right_margin = Inches(0.45)

    # Style defaults
    style = doc.styles["Normal"]
    font = style.font
    font.name = "Liberation Sans"
    font.size = Pt(8.5)

    # Red warning header
    hdr = doc.add_paragraph()
    set_para_compact(hdr, 0, 1)
    hdr.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = hdr.add_run("MODÈLE DE TEST — NE PAS UTILISER EN PRODUCTION")
    run.font.bold = True
    run.font.size = Pt(10)
    run.font.color.rgb = RGBColor(220, 38, 38)

    title = doc.add_paragraph()
    set_para_compact(title, 0, 2)
    title.alignment = WD_ALIGN_PARAGRAPH.CENTER
    t_run = title.add_run("RAPPORT D'EXPERTISE D'UN VÉHICULE (ANNEXE VII)")
    t_run.font.bold = True
    t_run.font.size = Pt(11)

    # Top info
    p_top = doc.add_paragraph()
    set_para_compact(p_top, 0, 2)
    p_top.add_run("N° PV : ").bold = True
    p_top.add_run("{{ pv_number }}    ")
    p_top.add_run("Date : ").bold = True
    p_top.add_run("{{ pv_date }}    ")
    p_top.add_run("Lieu : ").bold = True
    p_top.add_run("{{ lieu_expertise }}")

    p_owner = doc.add_paragraph()
    set_para_compact(p_owner, 0, 2)
    p_owner.add_run("Propriétaire : ").bold = True
    p_owner.add_run("{{ owner_name }}    ")
    p_owner.add_run("Documents présentés : ").bold = True
    p_owner.add_run("{{ documents_presentes }}")

    # Section 1: Identification
    h1 = doc.add_paragraph()
    set_para_compact(h1, 3, 1)
    r1 = h1.add_run("1. IDENTIFICATION")
    r1.bold = True
    r1.font.size = Pt(9.5)

    table_id = doc.add_table(rows=6, cols=4)
    table_id.alignment = WD_TABLE_ALIGNMENT.CENTER

    cells_id = [
        ("Constructeur", "{{ constructeur }}", "Marque", "{{ marque }}"),
        ("Genre", "{{ genre }}", "Type commercial", "{{ type_commercial }}"),
        ("Carrosserie", "{{ carrosserie }}", "Puissance (CV)", "{{ puissance_cv }}"),
        ("Places assises", "{{ places_assises }}", "Places debout", "{{ places_debout }}"),
        ("Essieux/roues", "{{ essieux_roues }}", "Roues motrices", "{{ roues_motrices }}"),
        ("Année production", "{{ annee_production }}", "État véhicule", "{{ etat_vehicule }}"),
    ]

    for row_idx, data in enumerate(cells_id):
        row = table_id.rows[row_idx]
        for col_idx in range(4):
            cell = row.cells[col_idx]
            cell.text = data[col_idx]
            p = cell.paragraphs[0]
            set_para_compact(p, 0, 1)
            if col_idx % 2 == 0:
                p.runs[0].bold = True

    # Section 2: Technical Specs
    h2 = doc.add_paragraph()
    set_para_compact(h2, 3, 1)
    r2 = h2.add_run("2. CARACTÉRISTIQUES TECHNIQUES")
    r2.bold = True
    r2.font.size = Pt(9.5)

    table_tech = doc.add_table(rows=6, cols=4)
    table_tech.alignment = WD_TABLE_ALIGNMENT.CENTER

    cells_tech = [
        ("Longueur", "{{ longueur }}", "Largeur", "{{ largeur }}"),
        ("Hauteur", "{{ hauteur }}", "PTAC", "{{ ptac }}"),
        ("PTRA", "{{ ptra }}", "Charge utile", "{{ charge_utile }}"),
        ("Moteur type", "{{ moteur_type }}", "Moteur genre", "{{ moteur_genre }}"),
        ("Nb cylindres", "{{ nb_cylindres }}", "Cylindrée", "{{ cylindree }}"),
        ("Carburant", "{{ carburant }}", "Alimentation", "{{ alimentation }}"),
    ]

    for row_idx, data in enumerate(cells_tech):
        row = table_tech.rows[row_idx]
        for col_idx in range(4):
            cell = row.cells[col_idx]
            cell.text = data[col_idx]
            p = cell.paragraphs[0]
            set_para_compact(p, 0, 1)
            if col_idx % 2 == 0:
                p.runs[0].bold = True

    p_trans = doc.add_paragraph()
    set_para_compact(p_trans, 1, 2)
    p_trans.add_run("Boîte de vitesse : ").bold = True
    p_trans.add_run("{{ boite_vitesse }}    ")
    p_trans.add_run("Transmission : ").bold = True
    p_trans.add_run("{{ transmission }}")

    # Section 3: Registration & VIN
    h3 = doc.add_paragraph()
    set_para_compact(h3, 3, 1)
    r3 = h3.add_run("3. IMMATRICULATION ET CHÂSSIS")
    r3.bold = True
    r3.font.size = Pt(9.5)

    p_vin = doc.add_paragraph()
    set_para_compact(p_vin, 0, 1)
    p_vin.add_run("Immatriculation : ").bold = True
    p_vin.add_run("{{ immatriculation }}    ")
    p_vin.add_run("1ère mise en circ. : ").bold = True
    p_vin.add_run("{{ date_mise_en_circulation }}    ")
    p_vin.add_run("Kilométrage : ").bold = True
    p_vin.add_run("{{ kilometrage }}    ")
    p_vin.add_run("Couleur : ").bold = True
    p_vin.add_run("{{ couleur }}")

    p_vin_detail = doc.add_paragraph()
    set_para_compact(p_vin_detail, 0, 2)
    p_vin_detail.add_run("VIN : ").bold = True
    p_vin_detail.add_run("{{ vin }}    ")
    p_vin_detail.add_run("Type mines : ").bold = True
    p_vin_detail.add_run("{{ vin_type_mines }}    ")
    p_vin_detail.add_run("Section : ").bold = True
    p_vin_detail.add_run("{{ vin_section }}")

    # Section 4: Conclusions
    h4 = doc.add_paragraph()
    set_para_compact(h4, 3, 1)
    r4 = h4.add_run("4. CONCLUSIONS & MENTIONS")
    r4.bold = True
    r4.font.size = Pt(9.5)

    p_mentions = doc.add_paragraph()
    set_para_compact(p_mentions, 0, 1)
    p_mentions.add_run("Transformation : {{r mention_a_subi }} {{r mention_na_pas_subi }} de transformation.\n")
    p_mentions.add_run("Conformité : Le véhicule {{r mention_conforme }} {{r mention_non_conforme }} aux normes.\n")
    p_mentions.add_run("Sigle constructeur : ").bold = True
    p_mentions.add_run("{{ sigle_constructeur }}")

    p_comm = doc.add_paragraph()
    set_para_compact(p_comm, 1, 2)
    p_comm.add_run("Commentaires et avis :\n").bold = True
    p_comm.add_run("{{ commentaires }}")

    p_sig = doc.add_paragraph()
    set_para_compact(p_sig, 2, 0)
    p_sig.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    p_sig.add_run("Fait à {{ ville_signature }}, le {{ pv_date }}\n")
    p_sig.add_run("L'Expert Agréé (Signature et cachet)")

    # Hard page break to guarantee Page 2
    doc.add_page_break()

    # Page 2: Photos Grid
    hdr2 = doc.add_paragraph()
    set_para_compact(hdr2, 0, 4)
    hdr2.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run2 = hdr2.add_run("PHOTOS DU VÉHICULE — PV N° {{ pv_number }} (VIN : {{ vin }})")
    run2.font.bold = True
    run2.font.size = Pt(11)

    table_photos = doc.add_table(rows=2, cols=2)
    table_photos.alignment = WD_TABLE_ALIGNMENT.CENTER

    photo_cells = [
        ("Compteur km", "{{ photo_km }}"),
        ("Châssis / VIN", "{{ photo_chassis }}"),
        ("Plaque constructeur", "{{ photo_plaque }}"),
        ("Extérieur", "{{ photo_exterior }}"),
    ]

    for idx, (label, tag) in enumerate(photo_cells):
        r = idx // 2
        c = idx % 2
        cell = table_photos.rows[r].cells[c]
        cell.width = Inches(3.4)
        p = cell.paragraphs[0]
        set_para_compact(p, 2, 2)
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.add_run(f"[{label}]\n").bold = True
        p.add_run(tag)

    doc.save(target)
    print(f"Dev template generated at: {target}")

if __name__ == "__main__":
    make_dev_template()

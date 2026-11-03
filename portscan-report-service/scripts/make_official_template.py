"""Build official pv_template.docx matching docs/reference/Amine,MCE(1541).pdf with pixel perfection.

This script creates the exact Word document template with all required tags:
- Header with Algerian national emblems and Arabic title
- Exact specifications layout
- Strikethrough mentions
- Conclusions table with red notice
- Aligned signature block with MEDEA / date beside official stamp
- Page 2 photo grid (2x2) with 4 distinct framed photo boxes and clean margins
"""

import os
from docx import Document
from docx.shared import Inches, Pt, RGBColor, Mm
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_ALIGN_VERTICAL
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

HERE = os.path.dirname(os.path.abspath(__file__))
SERVICE_DIR = os.path.dirname(HERE)
TEMPLATES_DIR = os.path.join(SERVICE_DIR, "templates")
ASSETS_DIR = os.path.join(TEMPLATES_DIR, "assets")

def set_cell_margins(cell, top=40, bottom=40, left=60, right=60):
    """Set inner padding for a table cell in twentieths of a point (dxa)."""
    tc = cell._tc
    tcPr = tc.get_or_add_tcPr()
    tcMar = OxmlElement('w:tcMar')
    for m, val in [('top', top), ('bottom', bottom), ('left', left), ('right', right)]:
        node = OxmlElement(f'w:{m}')
        node.set(qn('w:w'), str(val))
        node.set(qn('w:type'), 'dxa')
        tcMar.append(node)
    tcPr.append(tcMar)

def set_cell_borders(cell, top=None, bottom=None, left=None, right=None):
    """Set cell borders individually."""
    tc = cell._tc
    tcPr = tc.get_or_add_tcPr()
    tcBorders = OxmlElement('w:tcBorders')
    borders = {'top': top, 'bottom': bottom, 'left': left, 'right': right}
    for edge, border in borders.items():
        if border:
            b_el = OxmlElement(f'w:{edge}')
            b_el.set(qn('w:val'), border.get('val', 'single'))
            b_el.set(qn('w:sz'), str(border.get('sz', 4)))
            b_el.set(qn('w:space'), '0')
            b_el.set(qn('w:color'), border.get('color', 'auto'))
            tcBorders.append(b_el)
        else:
            b_el = OxmlElement(f'w:{edge}')
            b_el.set(qn('w:val'), 'none')
            tcBorders.append(b_el)
    tcPr.append(tcBorders)

def set_para_spacing(p, before=0, after=1, line_spacing=1.0):
    p.paragraph_format.space_before = Pt(before)
    p.paragraph_format.space_after = Pt(after)
    p.paragraph_format.line_spacing = line_spacing

def make_template():
    os.makedirs(TEMPLATES_DIR, exist_ok=True)
    target = os.path.join(TEMPLATES_DIR, "pv_template.docx")

    doc = Document()

    # 1. Page Margins (A4)
    for section in doc.sections:
        section.page_width = Mm(210)
        section.page_height = Mm(297)
        section.top_margin = Inches(0.32)
        section.bottom_margin = Inches(0.28)
        section.left_margin = Inches(0.48)
        section.right_margin = Inches(0.48)

    # Base font
    style = doc.styles["Normal"]
    font = style.font
    font.name = "Liberation Serif"
    font.size = Pt(8.5)
    font.color.rgb = RGBColor(0, 0, 0)

    # ----------------------------------------------------
    # HEADER TABLE (3 columns: Left Emblem | Center Title | Right Emblem)
    # ----------------------------------------------------
    hdr_table = doc.add_table(rows=1, cols=3)
    hdr_table.alignment = WD_TABLE_ALIGNMENT.CENTER
    hdr_table.autofit = False

    col_widths = [Inches(1.1), Inches(5.1), Inches(1.1)]
    for i, w in enumerate(col_widths):
        hdr_table.columns[i].width = w

    c_left = hdr_table.rows[0].cells[0]
    c_mid = hdr_table.rows[0].cells[1]
    c_right = hdr_table.rows[0].cells[2]

    for c in (c_left, c_mid, c_right):
        set_cell_borders(c)
        set_cell_margins(c, top=0, bottom=0, left=0, right=0)
        c.vertical_alignment = WD_ALIGN_VERTICAL.CENTER

    # Left emblem
    left_img = os.path.join(ASSETS_DIR, "left_emblem.png")
    if os.path.exists(left_img):
        p_l = c_left.paragraphs[0]
        set_para_spacing(p_l, 0, 0)
        p_l.alignment = WD_ALIGN_PARAGRAPH.LEFT
        p_l.add_run().add_picture(left_img, width=Inches(0.85))

    # Center text
    p_ar = c_mid.paragraphs[0]
    set_para_spacing(p_ar, 0, 1)
    p_ar.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_ar = p_ar.add_run("الجمهورية الجزائرية الديمقراطية الشعبية")
    r_ar.bold = True
    r_ar.font.size = Pt(13)
    r_ar.font.name = "Noto Naskh Arabic"

    p_mines = c_mid.add_paragraph()
    set_para_spacing(p_mines, 0, 1)
    p_mines.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_mines = p_mines.add_run("Administration des mines")
    r_mines.bold = True
    r_mines.font.size = Pt(11)

    p_annexe = c_mid.add_paragraph()
    set_para_spacing(p_annexe, 0, 1)
    p_annexe.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_annexe = p_annexe.add_run("Annexe VII")
    r_annexe.bold = True
    r_annexe.font.size = Pt(13)

    p_dot1 = c_mid.add_paragraph()
    set_para_spacing(p_dot1, 0, 1)
    p_dot1.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_dot1 = p_dot1.add_run("--------------------------")
    r_dot1.font.size = Pt(7)

    # Right emblem
    right_img = os.path.join(ASSETS_DIR, "right_emblem.png")
    if os.path.exists(right_img):
        p_r = c_right.paragraphs[0]
        set_para_spacing(p_r, 0, 0)
        p_r.alignment = WD_ALIGN_PARAGRAPH.RIGHT
        p_r.add_run().add_picture(right_img, width=Inches(0.85))

    # ----------------------------------------------------
    # EXPERT INFORMATION
    # ----------------------------------------------------
    p_exp = doc.add_paragraph()
    set_para_spacing(p_exp, 2, 1)
    p_exp.add_run("Nom de l'expert agréé :  ")
    r = p_exp.add_run("Sarl MOUAFKI Consort Expertise")
    r.bold = True

    p_agr = doc.add_paragraph()
    set_para_spacing(p_agr, 0, 2)
    p_agr.add_run("Références de l'agrément : ")
    r = p_agr.add_run("N°84/ECV/2020 du 23 février 2020")
    r.bold = True

    # ----------------------------------------------------
    # OWNER & DATE (Table for perfect horizontal alignment)
    # ----------------------------------------------------
    t_owner = doc.add_table(rows=2, cols=2)
    t_owner.alignment = WD_TABLE_ALIGNMENT.CENTER
    t_owner.columns[0].width = Inches(5.3)
    t_owner.columns[1].width = Inches(2.0)

    for row in t_owner.rows:
        for c in row.cells:
            set_cell_borders(c)
            set_cell_margins(c, top=0, bottom=0, left=0, right=0)

    # Row 0: Owner + Date
    p00 = t_owner.rows[0].cells[0].paragraphs[0]
    set_para_spacing(p00, 0, 1)
    p00.add_run("Nom du propriétaire de véhicule ou son représentant :     ")
    p00.add_run("{{ owner_name }}").bold = True

    p01 = t_owner.rows[0].cells[1].paragraphs[0]
    set_para_spacing(p01, 0, 1)
    p01.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    p01.add_run("date :   ")
    p01.add_run("{{ pv_date }}").bold = True

    # Row 1: Lieu
    p10 = t_owner.rows[1].cells[0].paragraphs[0]
    set_para_spacing(p10, 0, 2)
    p10.add_run("Lieu de l'expertise :     ")
    p10.add_run("{{ lieu_expertise }}").bold = True

    # ----------------------------------------------------
    # DOCUMENT TITLE BLOCK
    # ----------------------------------------------------
    p_title = doc.add_paragraph()
    set_para_spacing(p_title, 2, 1)
    p_title.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_t = p_title.add_run("Rapport d'expertise d'un véhicule")
    r_t.bold = True
    r_t.underline = True
    r_t.font.size = Pt(12)

    p_num = doc.add_paragraph()
    set_para_spacing(p_num, 0, 1)
    p_num.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_n = p_num.add_run("N° {{ pv_number }}            Du : {{ pv_date }}")
    r_n.bold = True
    r_n.font.size = Pt(10.5)

    p_dot2 = doc.add_paragraph()
    set_para_spacing(p_dot2, 0, 2)
    p_dot2.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_d2 = p_dot2.add_run("----------------------------------------")
    r_d2.font.size = Pt(7)

    # ----------------------------------------------------
    # INTRODUCTORY DECREE PARAGRAPH
    # ----------------------------------------------------
    p_law = doc.add_paragraph()
    set_para_spacing(p_law, 0, 2, line_spacing=1.05)
    p_law.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
    p_law.add_run(
        "En application des dispositions du décret exécutif n°18-05 du 27 Rabie Ethani 1439 correspondant au "
        "15 janvier 2018 fixant l'organisation du contrôle de conformité de véhicules et les modalités de  son exercice, "
        "j'ai effectué une expertise de conformité sur le véhicule présentant les prescriptions et caractéristiques "
        "techniques telles que fixées ci-dessous, sur la base des documents présentés. "
    )
    p_law.add_run("{{ documents_presentes }}").bold = True

    # ----------------------------------------------------
    # IDENTIFICATION HEADING
    # ----------------------------------------------------
    p_id_h = doc.add_paragraph()
    set_para_spacing(p_id_h, 2, 2)
    r_idh = p_id_h.add_run("Identification")
    r_idh.bold = True
    r_idh.font.size = Pt(9.5)

    # ----------------------------------------------------
    # TECHNICAL SPECS (14 exact lines matching reference)
    # ----------------------------------------------------
    specs_data = [
        [("Constructeur :", "{{ constructeur }}", 7.3)],
        [("Marque :", "{{ marque }}", 2.2), ("Genre :", "{{ genre }}", 1.8), ("Type :", "{{ type_commercial }} Carrosserie {{ carrosserie }}", 3.3)],
        [("N° d'immatriculation :", "{{ immatriculation }}", 3.6), ("date de 1ère mise en circulation", "{{ date_mise_en_circulation }}", 3.7)],
        [("Kilométrage :", "{{ kilometrage }}", 2.0), ("Couleur :", "{{ couleur }}", 2.4), ("Etat du véhicule :", "{{ etat_vehicule }}", 2.9)],
        [("Numéro d'identification du véhicule (VIN), composé de dix-sept (17) caractères :", "{{ vin }}", 7.3)],
        [("Type « mines », neuf (9) caractères :", "{{ vin_type_mines }}", 7.3)],
        [("Section d'identification du véhicule (n° dans la série du type), huit (8) caractères :", "{{ vin_section }}", 7.3)],
        [("Puissance administrative (CV) :", "{{ puissance_cv }}", 2.5), ("Nombre de places : assises", "{{ places_assises }}", 2.8), ("Debout :", "{{ places_debout }}", 2.0)],
        [("Nombre d'essieux/roues :", "{{ essieux_roues }}", 3.6), ("Emplacement des roues motrices :", "{{ roues_motrices }}", 3.7)],
        [("Longueur hors tout :", "{{ longueur }}", 2.4), ("Largeur hors tout :", "{{ largeur }}", 2.4), ("Hauteur hors tout :", "{{ hauteur }}", 2.5)],
        [("Poids du véhicule (PTAC) :", "{{ ptac }}", 2.3), ("Poids total roulant autorisé (PTRA) :", "{{ ptra }}", 2.8), ("Charge utile (CU) :", "{{ charge_utile }}", 2.2)],
        [("Moteur de type :", "{{ moteur_type }}", 2.4), ("Genre :", "{{ moteur_genre }}", 1.8), ("Nb cylindres :", "{{ nb_cylindres }}", 1.4), ("Cylindrée (cm3) :", "{{ cylindree }}", 1.7)],
        [("Carburant utilisé :", "{{ carburant }}", 3.6), ("Mode d'alimentation du moteur :", "{{ alimentation }}", 3.7)],
        [("Boite à vitesse :", "{{ boite_vitesse }}", 3.6), ("Type de transmission boîte de vitesse/ roues :", "{{ transmission }}", 3.7)],
    ]

    t_specs = doc.add_table(rows=len(specs_data), cols=1)
    t_specs.alignment = WD_TABLE_ALIGNMENT.CENTER
    t_specs.columns[0].width = Inches(7.3)

    for r_idx, items in enumerate(specs_data):
        cell = t_specs.rows[r_idx].cells[0]
        set_cell_borders(cell)
        set_cell_margins(cell, top=4, bottom=4, left=0, right=0)
        p = cell.paragraphs[0]
        set_para_spacing(p, 0, 0, line_spacing=1.0)
        for i, (lbl, val, _) in enumerate(items):
            if i > 0:
                p.add_run("      ")
            p.add_run(lbl + " ")
            p.add_run(val).bold = True

    # Dotted line
    p_dot3 = doc.add_paragraph()
    set_para_spacing(p_dot3, 1, 2)
    p_dot3.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_d3 = p_dot3.add_run("--------------------------------------------------")
    r_d3.font.size = Pt(7)

    # ----------------------------------------------------
    # CONFORMITY STATEMENTS & STRIKE-THROUGHS
    # ----------------------------------------------------
    p_conf1 = doc.add_paragraph()
    set_para_spacing(p_conf1, 0, 1)
    p_conf1.add_run("Les constatations et vérifications effectuées montrent que le véhicule présenté à l'expertise de conformité :")

    p_conf2 = doc.add_paragraph()
    set_para_spacing(p_conf2, 0, 1)
    p_conf2.add_run("{{r mention_a_subi }} /{{r mention_na_pas_subi }} (1) de transformation dans le châssis et/ou dans la carrosserie susceptible de modifier sa situation au regard des dispositions et prescriptions techniques et réglementaires,")

    p_conf3 = doc.add_paragraph()
    set_para_spacing(p_conf3, 0, 2)
    p_conf3.add_run("{{r mention_conforme }} (1)/{{r mention_non_conforme }} (1) aux prescriptions mentionnées ci-dessus et à la réglementation en vigueur.")

    # ----------------------------------------------------
    # CONCLUSIONS TABLE
    # ----------------------------------------------------
    p_tbl_hdr = doc.add_paragraph()
    set_para_spacing(p_tbl_hdr, 2, 1)
    r_th = p_tbl_hdr.add_run("Conclusions des constatations et vérifications :")
    r_th.bold = True
    r_th.font.size = Pt(9)

    border_spec = {'val': 'single', 'sz': 4, 'color': '000000'}

    t_conc = doc.add_table(rows=4, cols=1)
    t_conc.alignment = WD_TABLE_ALIGNMENT.CENTER
    t_conc.columns[0].width = Inches(7.3)

    # Row 1: Identification & plage de frappe
    c1 = t_conc.rows[0].cells[0]
    set_cell_borders(c1, top=border_spec, bottom=border_spec, left=border_spec, right=border_spec)
    set_cell_margins(c1, top=25, bottom=25, left=50, right=50)
    p1 = c1.paragraphs[0]
    set_para_spacing(p1, 0, 0)
    p1.add_run("Identification & plage de frappe  ").bold = True
    p1.add_run("frappé selon caractères normalisés, semblables à l'origine conforme et concordant avec document présenté.-.")

    # Row 2: Sigles du constructeur
    c2 = t_conc.rows[1].cells[0]
    set_cell_borders(c2, top=border_spec, bottom=border_spec, left=border_spec, right=border_spec)
    set_cell_margins(c2, top=25, bottom=25, left=50, right=50)
    p2 = c2.paragraphs[0]
    set_para_spacing(p2, 0, 0)
    p2.add_run("Sigles du constructeur ")
    p2.add_run("{{ sigle_constructeur }}").bold = True

    # Row 3: AUTRES
    c3 = t_conc.rows[2].cells[0]
    set_cell_borders(c3, top=border_spec, bottom=border_spec, left=border_spec, right=border_spec)
    set_cell_margins(c3, top=25, bottom=25, left=50, right=50)
    p3 = c3.paragraphs[0]
    set_para_spacing(p3, 0, 0)
    p3.add_run("AUTRES : ").bold = True
    p3.add_run("indications et caractéristiques concordantes avec documents présenté")

    # Row 4: Autres commentaires et avis + red notice
    c4 = t_conc.rows[3].cells[0]
    set_cell_borders(c4, top=border_spec, bottom=border_spec, left=border_spec, right=border_spec)
    set_cell_margins(c4, top=25, bottom=25, left=50, right=50)
    p4 = c4.paragraphs[0]
    set_para_spacing(p4, 0, 1)
    p4.add_run("Autres commentaires et avis :\n").bold = True
    p4.add_run("{{ commentaires }}\n")
    p4.add_run("ANNEE DE PRODUCTION ").bold = True
    p4.add_run("{{ annee_production }}").bold = True

    p4_red = c4.add_paragraph()
    set_para_spacing(p4_red, 1, 0)
    p4_red.alignment = WD_ALIGN_PARAGRAPH.CENTER
    r_red = p4_red.add_run(
        "Rapport établi à la demande du mandant sous toute réserve quant à l'origine et à l'authenticité des documents "
        "présentés en retirant la responsabilité s'il y a modification ou transformation ou vice caché"
    )
    r_red.bold = True
    r_red.font.size = Pt(8.0)
    r_red.font.color.rgb = RGBColor(220, 20, 20)

    # ----------------------------------------------------
    # SIGNATURE BLOCK & OFFICIAL STAMP
    # ----------------------------------------------------
    # Top of signature area: vu, approuvé et enregistré
    p_sig_title = doc.add_paragraph()
    set_para_spacing(p_sig_title, 4, 1)
    p_sig_title.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    p_sig_title.paragraph_format.right_indent = Inches(0.4)
    r_s1 = p_sig_title.add_run("vu, approuvé et enregistré\n")
    r_s1.bold = True
    r_s2 = p_sig_title.add_run("L'expert agréé/nom, prénoms, signature et cachet")
    r_s2.bold = True

    # 3-column table: Footnote (Left) | Ville/Date (Center) | Stamp & Signature (Right)
    t_sig = doc.add_table(rows=1, cols=3)
    t_sig.alignment = WD_TABLE_ALIGNMENT.CENTER
    t_sig.columns[0].width = Inches(2.5)  # Footnote
    t_sig.columns[1].width = Inches(2.2)  # Ville and Date
    t_sig.columns[2].width = Inches(2.6)  # Official Stamp & Signature

    for c in t_sig.rows[0].cells:
        set_cell_borders(c)
        set_cell_margins(c, top=0, bottom=0, left=0, right=0)
        c.vertical_alignment = WD_ALIGN_VERTICAL.CENTER

    # Cell 0: Footnote
    p_ft = t_sig.rows[0].cells[0].paragraphs[0]
    set_para_spacing(p_ft, 0, 0)
    p_ft.alignment = WD_ALIGN_PARAGRAPH.LEFT
    r_ft = p_ft.add_run("(1) : Barrer la mention inutile.")
    r_ft.bold = True
    r_ft.font.size = Pt(8.5)

    # Cell 1: Ville and Date (beside the stamp)
    p_vd = t_sig.rows[0].cells[1].paragraphs[0]
    set_para_spacing(p_vd, 0, 0)
    p_vd.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    r_vd = p_vd.add_run("{{ ville_signature }}   Le {{ pv_date }}")
    r_vd.bold = True
    r_vd.font.size = Pt(9.5)

    # Cell 2: Stamp image
    stamp_img = os.path.join(ASSETS_DIR, "official_stamp.png")
    if os.path.exists(stamp_img):
        p_stamp = t_sig.rows[0].cells[2].paragraphs[0]
        set_para_spacing(p_stamp, 0, 0)
        p_stamp.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p_stamp.add_run().add_picture(stamp_img, width=Inches(2.5))

    # ----------------------------------------------------
    # HARD PAGE BREAK TO PAGE 2 (PHOTOS GRID)
    # ----------------------------------------------------
    doc.add_page_break()

    # Page 2: 2x2 Photo Grid with clean spacing margins (3 cols x 3 rows)
    # Col 0: Photo (3.5 in) | Col 1: Spacer (0.2 in) | Col 2: Photo (3.5 in)
    # Row 0: Photo row (4.8 in) | Row 1: Spacer row (0.15 in) | Row 2: Photo row (4.8 in)
    t_photos = doc.add_table(rows=3, cols=3)
    t_photos.alignment = WD_TABLE_ALIGNMENT.CENTER
    t_photos.columns[0].width = Inches(3.55)
    t_photos.columns[1].width = Inches(0.20)
    t_photos.columns[2].width = Inches(3.55)

    photo_matrix = [
        [("chassis", "{{ photo_chassis }}"), None, ("exterior", "{{ photo_exterior }}")],
        [None, None, None],
        [("km", "{{ photo_km }}"), None, ("plaque", "{{ photo_plaque }}")],
    ]

    photo_border = {'val': 'single', 'sz': 4, 'color': '555555'}

    for r_idx in range(3):
        row = t_photos.rows[r_idx]
        trPr = row._tr.get_or_add_trPr()
        trHeight = OxmlElement('w:trHeight')
        if r_idx == 1:
            trHeight.set(qn('w:val'), '250')  # spacer row
        else:
            trHeight.set(qn('w:val'), '6800')  # ~4.7 inches per photo row
            trHeight.set(qn('w:hRule'), 'exact')
        trPr.append(trHeight)

        for c_idx in range(3):
            c = row.cells[c_idx]
            cell_data = photo_matrix[r_idx][c_idx]
            if cell_data is not None:
                set_cell_borders(c, top=photo_border, bottom=photo_border, left=photo_border, right=photo_border)
                set_cell_margins(c, top=30, bottom=30, left=30, right=30)
                c.vertical_alignment = WD_ALIGN_VERTICAL.CENTER

                tag = cell_data[1]
                p = c.paragraphs[0]
                set_para_spacing(p, 0, 0)
                p.alignment = WD_ALIGN_PARAGRAPH.CENTER
                p.add_run(tag)
            else:
                set_cell_borders(c)
                set_cell_margins(c, top=0, bottom=0, left=0, right=0)
                p = c.paragraphs[0]
                set_para_spacing(p, 0, 0)

    doc.save(target)
    print(f"Official template successfully created at: {target}")

if __name__ == "__main__":
    make_template()

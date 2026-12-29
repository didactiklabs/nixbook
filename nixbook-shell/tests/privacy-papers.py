#!/usr/bin/env python3
"""The privacy mask on the user's papers (45-privacy.py, PAPER_TOOLS): what
identifies someone is hidden, what a model reasons with stays, and each
placeholder comes back to its value. A scratch home, invented people."""

import json
import os
import shutil
import sys
import tempfile

tmp = tempfile.mkdtemp()
for var, name in (("HOME", "home"), ("XDG_STATE_HOME", "state"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache"),
                  ("XDG_RUNTIME_DIR", "run")):
    os.environ[var] = os.path.join(tmp, name)
    os.makedirs(os.environ[var], mode=0o700)
os.environ["NIXBOOK_PRIVACY_PSEUDONYMS"] = "0"
for d in ("state/nixbook-accounts", "state/nixbook-shell", "config/nixbook-shell"):
    os.makedirs(os.path.join(tmp, d))
with open(os.path.join(tmp, "state/nixbook-accounts/contacts.json"), "w", encoding="utf-8") as f:
    json.dump({"sections": {"a": {"contacts": [
        {"id": "a:1", "name": "Élodie Martin", "givenName": "Élodie", "familyName": "Martin", "phones": [{"value": "+33 6 12 34 56 78"}]},
        {"id": "a:2", "name": "Noor Le Goff", "givenName": "Noor", "familyName": "Le Goff"}]}}}, f)
main = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "desktop-mcp.py")
dm = {"__name__": "desktop_mcp", "__file__": main}
with open(main, encoding="utf-8") as f:
    exec(compile(f.read(), main, "exec"), dm)

failed = 0


def check(name, got, want):
    global failed
    if got == want:
        print(f"ok   - {name}")
    else:
        failed += 1
        print(f"FAIL - {name}: got {got!r}, want {want!r}")


def paper(text):
    return dm["mask_text"](text, paper=True)


def hidden(name, text, secret, kind):
    """secret gone, a placeholder of this kind there, and back again."""
    for how, t in (("", text), (" (in JSON)", json.dumps(text, ensure_ascii=False))):
        s = secret if not how else json.dumps(secret, ensure_ascii=False)[1:-1]
        got = paper(t)
        check(name + how, (s in got, f"⟦{kind}" in got), (False, True))
        # As it was first written: one value, one placeholder, however spaced.
        flat = lambda v: "".join(v.split()).lower()
        check(name + how + ": back", flat(secret) in flat(dm["unmask_text"](got)), True)


def kept(name, text):
    check(name + ": kept", paper(text), text)


# -- people the mask knows, as papers write them
check("a name starting a line, in JSON", dm["mask_text"](json.dumps("Bonjour,\nÉlodie Martin\nParis", ensure_ascii=False)),
      '"Bonjour,\\n⟦Person 1⟧\\nParis"')
check("a name over a line break, in JSON", dm["mask_text"](r'"Élodie\nMartin"'), '"⟦Person 1⟧"')
check("family name first", dm["mask_text"]("MARTIN Élodie; Martin, Elodie; LE GOFF Noor"), "⟦Person 1⟧; ⟦Person 1⟧; ⟦Person 2⟧")
check("after a title", dm["mask_text"]("Mme MARTIN, M. et Mme Le Goff, Monsieur Martin"),
      "Mme ⟦Person 1 last⟧, M. et Mme ⟦Person 2 last⟧, Monsieur ⟦Person 1 last⟧")
check("and back", dm["unmask_text"]("Mme ⟦Person 1 last⟧"), "Mme Martin")
check("a family name alone is anyone's", dm["mask_text"]("Martin Luther King, Aston Martin, rue Martin"), "Martin Luther King, Aston Martin, rue Martin")
os.environ["NIXBOOK_PRIVACY_PSEUDONYMS"] = "1"
full = dm["mask_text"]("Élodie Martin")
check("pseudonyms: the title's name is the full name's", dm["mask_text"]("Mme MARTIN"), "Mme " + full.split()[1])
check("pseudonyms: and back", dm["unmask_text"]("Mme " + full.split()[1]), "Mme Martin")
os.environ["NIXBOOK_PRIVACY_PSEUDONYMS"] = "0"

# -- numbers with a checksum: anywhere
for name, text, secret, kind in (
        ("an IBAN over a line break", "IBAN FR14 2004 1010\n0505 0001 3M02 606\nBIC PSSTFRPP", "FR14 2004 1010\n0505 0001 3M02 606", "IBAN"),
        ("an IBAN before its BIC", "BE68 5390 0754 7034 BIC GKCCBEBB", "BE68 5390 0754 7034", "IBAN"),
        ("a social security number", "N° SS : 1 85 05 78 006 084 91", "1 85 05 78 006 084 91", "SocialSecurity"),
        ("one without spaces", "NIR 185057800608491.", "185057800608491", "SocialSecurity"),
        # -- a paper's own
        ("a stranger's phone", "Tél. 01 98 76 54 32", "01 98 76 54 32", "Phone"),
        ("dots", "Fax 01.98.76.54.33", "01.98.76.54.33", "Phone"),
        ("one written together, called a phone", "Tel: 0198765434", "0198765434", "Phone"),
        ("an international one", "Call +49 30 1234567 now", "+49 30 1234567", "Phone"),
        ("a tax number", "Numéro fiscal : 30 23 217 600 053", "30 23 217 600 053", "TaxNumber"),
        ("a passport", "Passeport n° 12AB34567", "12AB34567", "Passport"),
        ("an identity card", "Carte nationale d'identité n° D2H6862M2", "D2H6862M2", "IdCard"),
        ("a street", "M. Test\n12 rue des Lilas\n75011 Paris", "12 rue des Lilas", "Address"),
        ("a street in a sentence", "Le bien situé 12 bis, avenue du Général de Gaulle est loué", "12 bis, avenue du Général de Gaulle", "Address"),
        ("a street in capitals", "4 ALLEE DE L'EUROPE 92110 CLICHY", "4 ALLEE DE L'EUROPE", "Address"),
        ("a street in lower case, its postal code after", "12 rue des lilas, 75011 paris", "12 rue des lilas", "Address"),
        ("a square", "3 place de la République, 35000 Rennes", "3 place de la République", "Address"),
        ("a German street", "Hauptstraße 5, 10115 Berlin", "Hauptstraße 5", "Address"),
        ("an English one", "at 221B Baker Street, London", "221B Baker Street", "Address")):
    hidden(name, text, secret, kind)

# -- what a model needs is left alone
check("the postal code, city and the rest of the sentence stay", paper("Le bien situé 12 rue des Lilas 75011 Paris est loué 950,00 EUR"),
      "Le bien situé ⟦Address 1⟧ 75011 Paris est loué 950,00 EUR")
check("the same value, the same placeholder", paper("01 98 76 54 32 / 01.98.76.54.32").count("⟦Phone 1⟧"), 2)
for name, text in (
        ("dates", "Né le 14/05/1985, le 01.02.2026, 2026-12-29, du 01 02 2026 au 28 02 2026"),
        ("amounts", "Net à payer 3 412,77 EUR, 1 234 567,89 €, +1 234 567,89, -12 345 678 901,00"),
        ("references", "Facture FA-2026-001234, client 0123456789, contrat 9876543210123, dossier 12AB34567"),
        ("a wrong social security key", "1 85 05 78 006 084 36"),
        ("a wrong tax key", "30 23 217 600 054"),
        ("companies", "EDF, SIRET 552 081 317 66522, TVA FR03552081317, RCS Paris 552 081 317"),
        ("a meter and a table", "PDL 12345678901234  HP 01 234  HC 05 678  10 20 30 40 50"),
        ("words that aren't a street", "12 cours particuliers, 3 places de parking, 2 passages, 1 route barrée, 4 quais"),
        ("what it is about", "Diagnostic : diabète de type 2. Préavis de 3 mois, article 15 de la loi du 6 juillet 1989."),
        ("a JSON reply", '{"id": 7, "correspondent": 12, "tags": [1, 85, 5], "created": "2026-05-14", "archive_serial_number": 1234567890}'),
        ("an escaped backslash", r'"C:\\new\\table"')):
    kept(name, text)

# -- only papers
web = "12 rue des Lilas 75011 Paris, 01 98 76 54 32"
check("elsewhere, a stranger's phone and street are public", dm["mask_text"](web), web)
hook = lambda tool: dm["privacy_hook_answer"]({"hook_event_name": "PostToolUse", "tool_name": tool, "tool_response": [{"type": "text", "text": web}]})
check("the hook: Paperless is papers", "⟦Address" in json.dumps(hook("mcp__paperless__document_get"), ensure_ascii=False), True)
check("the hook: another server isn't", hook("mcp__nixos__search"), None)
check("placeholders explained", "⟦Address 1⟧ a street" in dm["PRIVACY_PROMPT"], True)

# A long scan costs nothing to notice.
import time
scan = ("Le bien situé 12 rue des Lilas 75011 Paris, tél. 01 98 76 54 32, loyer 950,00 EUR le 14/05/2026. " * 1500)
start = time.monotonic()
paper(scan)
took = time.monotonic() - start
check(f"150 KB in under 1.5 s ({took:.2f} s)", took < 1.5, True)
long = "12 rue " + "de la " * 20000 + "1234 " * 5000 + "A" * 50000 + " Rue" * 5000
start = time.monotonic()
paper(long)
took = time.monotonic() - start
check(f"a hostile text too ({took:.2f} s)", took < 3, True)

shutil.rmtree(tmp, ignore_errors=True)
sys.exit(1 if failed else 0)

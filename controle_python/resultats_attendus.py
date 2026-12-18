"""Calcule, avec le modèle de contrôle, les mêmes tables que le programme SAS (valeurs attendues)."""
import os
import numpy as np, pandas as pd
import modele as m
from decomposition import markov_constant, ETAPES

ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, "..", "resultats_attendus")
os.makedirs(SORTIE, exist_ok=True)
SEXES = {"F": "Femme", "H": "Homme"}

def ligne(r):
    return {"age": r["age"], "sexe": SEXES[r["sexe"]], "prime_unique": r["prime_unique"], "annuite": r["annuite_cotisations"],
            "prime_annuelle": r["prime_annuelle"], "esp_autonome": r["esperance_autonome"], "esp_dependance": r["esperance_dependance"],
            "proba_demence": r["proba_dem"], "proba_physique": r["proba_dp"]}

# Reproduction du mémoire (coûts 12 000 / 18 000 / 24 000, taux 3 %, 20 ans)
def memoire(x, s):
    idem, idp, itot = (m.incidence(c, s)[x] for c in ("dem", "dp", "dem_dp"))
    qa = m.mort_autonome(s).loc[0, 2024]
    col = int(min(max(x, 60), 110))
    qd, qp, qt = (m.mort_dependant(c, s)[col].iloc[0] for c in ("dem", "dp", "dem_dp"))
    P = np.array([[1-idem-idp-itot-qa, idem, idp, itot, qa], [0, 1-itot-qd, 0, itot, qd],
                  [0, 0, 1-itot-qp, itot, qp], [0, 0, 0, 1-qt, qt], [0, 0, 0, 0, 1]])
    e = np.array([1, 0, 0, 0, 0.]); v = 0
    for t in range(1, 21):
        e = e @ P; v += e @ np.array([0, 12000, 18000, 24000, 0]) / 1.03 ** t
    return v

pd.DataFrame([{"age": x, "sexe": SEXES[s], "cout_actualise": memoire(x, s)} for x in (65, 80) for s in "FH"]) \
  .to_csv(f"{SORTIE}/memoire.csv", index=False)

rows = []
for x in (65, 80):
    for s in "FH":
        vals = [markov_constant(x, s, e) for e in range(4)]
        vals.append(m.tarifer(x, s, taux=0.03, franchise=0, carence=0, horizon=240)["prime_unique"])
        vals.append(m.tarifer(x, s, taux=0.03, franchise=0, carence=0)["prime_unique"])
        rows += [{"age": x, "sexe": SEXES[s], "etape": i, "libelle": ETAPES[i], "valeur": v} for i, v in enumerate(vals)]
pd.DataFrame(rows).to_csv(f"{SORTIE}/decomposition.csv", index=False)

pd.DataFrame([ligne(m.tarifer(x, s)) for x in range(50, 81) for s in "FH"]).to_csv(f"{SORTIE}/primes.csv", index=False)

# Contrôle : table des autonomes 2024 figée
orig = m.mort_autonome
ctrl = []
for s in "FH":
    t = orig(s).copy()
    for c in t.columns: t[c] = t[2024]
    m.mort_autonome = lambda sx, t=t: t
    r = ligne(m.tarifer(60, s)); r["esp_totale"] = r["esp_autonome"] + r["esp_dependance"]; ctrl.append(r)
    m.mort_autonome = orig
pd.DataFrame(ctrl).to_csv(f"{SORTIE}/controles.csv", index=False)

SCEN = [("Scénario central", {}), ("Taux technique 0,5 %", {"taux": 0.005}), ("Taux technique 2 %", {"taux": 0.02}),
        ("Taux technique 3 %", {"taux": 0.03}), ("Incidence -20 %", {"choc_inc": 0.8}), ("Incidence +20 %", {"choc_inc": 1.2}),
        ("Mortalité des autonomes -20 %", {"choc_mort_aut": 0.8}), ("Mortalité des autonomes +20 %", {"choc_mort_aut": 1.2}),
        ("Mortalité en dépendance -20 %", {"choc_mort_dep": 0.8}), ("Mortalité en dépendance +20 %", {"choc_mort_dep": 1.2}),
        ("Sans franchise", {"franchise": 0}), ("Franchise de 6 mois", {"franchise": 6}),
        ("Sans délai de carence", {"carence": 0}), ("Délai de carence de 3 ans", {"carence": 36})]
sens = []
for k, (lib, kw) in enumerate(SCEN, 1):
    for s in "FH":
        r = ligne(m.tarifer(60, s, **kw)); r.update(scenario=k, libelle=lib); sens.append(r)
sens = pd.DataFrame(sens)
centre = sens[sens.scenario == 1].set_index("sexe").prime_annuelle
sens["ecart"] = sens.prime_annuelle / sens.sexe.map(centre) - 1
sens.to_csv(f"{SORTIE}/sensibilites_ecarts.csv", index=False)
print("Tables écrites dans", os.path.abspath(SORTIE))

# Prime unisexe (tarification selon le sexe interdite depuis le 21 décembre 2012)
p = pd.read_csv(f"{SORTIE}/primes.csv")
f, h = p[p.sexe == "Femme"].set_index("age"), p[p.sexe == "Homme"].set_index("age")
pd.DataFrame([{"age": a, "part_femmes": w,
               "prime_annuelle": (w * f.prime_unique[a] + (1 - w) * h.prime_unique[a]) / (w * f.annuite[a] + (1 - w) * h.annuite[a]),
               "prime_femme": f.prime_annuelle[a], "prime_homme": h.prime_annuelle[a]}
              for a in f.index for w in (0.4, 0.5, 0.6)]).to_csv(f"{SORTIE}/primes_unisexe.csv", index=False)

"""Effet de chaque correction, de la méthode du mémoire au modèle de la version 2.

Mesure commune : valeur actuelle d'une rente de 12 000 € par an (1 000 € par mois) versée en cas de
dépendance, quelle qu'en soit la cause, pour une personne autonome à l'âge x, au taux de 3 %.
"""
import os
import numpy as np, pandas as pd
import modele as m

def markov_constant(x, s, etape, r=0.03, T=20, C=12000.0):
    idem, idp = m.incidence("dem", s)[x], m.incidence("dp", s)[x]
    itot = m.incidence("dem_dp", s)[x]
    q_aut = m.mort_autonome(s).loc[0, 2024] if etape < 2 else m.mort_autonome(s).loc[x, 2027]
    def qdep(c):
        q = m.mort_dependant(c, s)[int(min(max(x, 60), 110))].to_numpy()
        return q[0] if etape < 3 else 1 - np.prod(1 - q[:12])      # mois 0 seul, ou vraie première année
    if etape == 0:   # mémoire : état « dépendance totale » en plus, alimenté par l'incidence toutes causes
        qd, qp, qt = qdep("dem"), qdep("dp"), qdep("dem_dp")
        P = np.array([[1-idem-idp-itot-q_aut, idem, idp, itot, q_aut],
                      [0, 1-itot-qd, 0, itot, qd], [0, 0, 1-itot-qp, itot, qp],
                      [0, 0, 0, 1-qt, qt], [0, 0, 0, 0, 1]])
        cout = np.array([0, C, C, C, 0])
    else:            # 4 états : autonome, démence, physique, décès
        qd, qp = qdep("dem"), qdep("dp")
        P = np.array([[1-idem-idp-q_aut, idem, idp, q_aut], [0, 1-qd, 0, qd], [0, 0, 1-qp, qp], [0, 0, 0, 1]])
        cout = np.array([0, C, C, 0])
    e = np.zeros(len(P)); e[0] = 1; v = 0.0
    for t in range(1, T + 1):
        e = e @ P; v += e @ cout / (1 + r) ** t
    return v

ETAPES = [
    "0. Méthode du mémoire",
    "1. Suppression du double comptage",
    "2. Mortalité des autonomes à l'âge réel",
    "3. Mortalité en dépendance sur une vraie année",
    "4. Modèle mensuel qui vieillit (20 ans)",
    "5. Rente viagère (jusqu'au décès)",
]

def decomposition(x, s):
    vals = [markov_constant(x, s, e) for e in range(4)]
    vals.append(m.tarifer(x, s, taux=0.03, franchise=0, carence=0, horizon=240)["prime_unique"])
    vals.append(m.tarifer(x, s, taux=0.03, franchise=0, carence=0)["prime_unique"])
    return vals

if __name__ == "__main__":
    lignes = []
    for x in (65, 80):
        for s in ("F", "H"):
            for e, v in zip(ETAPES, decomposition(x, s)):
                lignes.append({"age": x, "sexe": s, "etape": e, "valeur": round(v, 2)})
    df = pd.DataFrame(lignes)
    print(df.pivot_table(index="etape", columns=["age", "sexe"], values="valeur").round(0))
    df.to_csv(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "resultats_attendus", "decomposition.csv"), index=False)

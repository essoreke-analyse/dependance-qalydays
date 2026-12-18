"""Modèle de référence (contrôle) de la version 2 : valorisation et tarification d'une rente dépendance.

Sert uniquement à vérifier les résultats du code SAS IML. Mêmes hypothèses, même pas de temps.

États : autonome, dépendant par démence (dem), dépendant physique (dp), décédé.
Pas de temps mensuel. Souscription le 1er janvier ANNEE_DEPART, à l'âge entier x.
"""
from functools import lru_cache
import numpy as np
import pandas as pd

import os
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "donnees_a_deposer_sur_sas")
CAUSES = ("dem", "dp")
SEXE_DEP = {"F": "F", "H": "M"}       # suffixe des fichiers de survie en dépendance
SEXE_INC = {"F": "F", "H": "M"}       # modalité de la colonne sexe des tables d'incidence


@lru_cache(None)
def incidence(cause, sexe):
    t = pd.read_csv(f"{D}/table_{cause}.csv", index_col=0)
    s = t[t.sexe == SEXE_INC[sexe]].set_index("age").taux
    return s.reindex(range(0, 122)).ffill().fillna(0.0).to_numpy()   # âges > 100 : valeur de 100


@lru_cache(None)
def mort_autonome(sexe):
    """q annuels des autonomes, âge 0 à 120 en lignes, années 2008 à 2060 en colonnes."""
    t = pd.read_csv(f"{D}/stat_dc_dem_dp_2_qmAjuste_{sexe}.csv", sep=";", decimal=",")
    t.columns = [int(c[1:]) for c in t.columns]
    return t


@lru_cache(None)
def mort_dependant(cause, sexe):
    """q mensuels selon l'ancienneté (lignes, 0 à 611 mois) et l'âge d'entrée (colonnes, 60 à 110)."""
    t = pd.read_csv(f"{D}/{cause}_2_{SEXE_DEP[sexe]}_qMensuelsAjustesP.csv", sep=";", decimal=",")
    t.columns = [int(c) for c in t.columns]
    return t


def mensuel(q):
    return 1.0 - (1.0 - np.clip(q, 0, 1)) ** (1 / 12)


def survie_dependance(cause, sexe, age_entree, choc_mort_dep=1.0):
    """S[k] = probabilité d'être encore en vie k mois après l'entrée en dépendance."""
    a = int(min(max(age_entree, 60), 110))
    q = np.clip(mort_dependant(cause, sexe)[a].to_numpy() * choc_mort_dep, 0, 1)
    return np.concatenate([[1.0], np.cumprod(1 - q)])


def projeter(x, sexe, annee_depart=2027, choc_inc=1.0, choc_mort_aut=1.0, choc_mort_dep=1.0):
    """Probabilités mensuelles : autonome en début de mois t, entrées en dépendance par cause au mois t."""
    n = (121 - x) * 12
    A = np.zeros(n + 1); A[0] = 1.0
    entrees = {c: np.zeros(n) for c in CAUSES}
    deces_aut = np.zeros(n)
    tq = mort_autonome(sexe)
    for t in range(n):
        age = x + t // 12
        annee = min(annee_depart + t // 12, 2060)
        q_m = mensuel(min(tq.loc[min(age, 120), annee] * choc_mort_aut, 1.0))
        i_m = {c: mensuel(min(incidence(c, sexe)[age] * choc_inc, 1.0)) for c in CAUSES}
        sortie = q_m + sum(i_m.values())
        if sortie > 1:                               # garde-fou : ne se produit pas avec les tables QalyDays
            q_m, i_m = q_m / sortie, {c: v / sortie for c, v in i_m.items()}
        for c in CAUSES:
            entrees[c][t] = A[t] * i_m[c]
        deces_aut[t] = A[t] * q_m
        A[t + 1] = A[t] - deces_aut[t] - sum(entrees[c][t] for c in CAUSES)
    return A, entrees, deces_aut


def tarifer(x, sexe, taux=0.01, rente=1000.0, franchise=3, carence=12, horizon=None, **chocs):
    """Prime unique et prime annuelle pure d'une rente mensuelle viagère versée en cas de dépendance.

    Entrée en dépendance à la fin du mois t (instant t+1). Pas de garantie si l'entrée a lieu
    pendant la carence (instant <= carence). Rente versée au début de chaque mois de dépendance
    à partir du mois `franchise`, tant que l'assuré est en vie. Cotisation annuelle payée
    d'avance, à vie, tant que l'assuré est autonome.
    """
    A, entrees, _ = projeter(x, sexe, **{k: v for k, v in chocs.items() if k in ("choc_inc", "choc_mort_aut", "choc_mort_dep")})
    v = 1 / (1 + taux) ** (1 / 12)
    vap_prestations = 0.0
    duree_dep = 0.0
    for c in CAUSES:
        for t, p in enumerate(entrees[c]):
            if p == 0:
                continue
            tau = t + 1
            S = survie_dependance(c, sexe, x + tau // 12, chocs.get("choc_mort_dep", 1.0))
            k = np.arange(len(S))
            duree_dep += p * S[:-1].sum()
            if tau <= carence:
                continue
            m = k >= franchise
            if horizon is not None:
                m &= (tau + k) < horizon
            vap_prestations += p * rente * np.sum(S[m] * v ** (tau + k[m]))
    annuite = sum(A[12 * y] * (1 + taux) ** -y for y in range(len(A) // 12 + 1) if 12 * y < len(A))
    return {
        "age": x, "sexe": sexe, "taux": taux,
        "prime_unique": vap_prestations,
        "annuite_cotisations": annuite,
        "prime_annuelle": vap_prestations / annuite,
        "esperance_autonome": A[:-1].sum() / 12,
        "esperance_dependance": duree_dep / 12,
        "proba_dem": entrees["dem"].sum(),
        "proba_dp": entrees["dp"].sum(),
    }


if __name__ == "__main__":
    for s in ("F", "H"):
        r = tarifer(60, s)
        print({k: (round(v, 4) if isinstance(v, float) else v) for k, v in r.items()})

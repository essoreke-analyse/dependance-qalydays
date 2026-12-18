"""Transcription ligne à ligne du module SAS IML `tarifer` (indices SAS = indice Python + 1),
pour vérifier qu'il donne exactement les mêmes résultats que le modèle de référence."""
import numpy as np
import modele as m

def vect_inc(c, s):
    return m.incidence(c, s)               # déjà indexé par âge 0..121

def survie(q, choc):
    qq = np.minimum(q * choc, 1)
    S = np.ones((len(qq) + 1, qq.shape[1]))
    for k in range(1, len(qq) + 1):
        S[k] = S[k - 1] * (1 - qq[k - 1])
    return S

def tarifer_sas(x, s, taux, rente, franchise, carence, horizon, cinc, cmaut, cmdep, anfixe):
    idem, idp = vect_inc("dem", s), vect_inc("dp", s)
    qa = m.mort_autonome(s).to_numpy()
    Sd = survie(m.mort_dependant("dem", s).to_numpy(), cmdep)
    Sp = survie(m.mort_dependant("dp", s).to_numpy(), cmdep)
    n = (121 - x) * 12
    A = np.zeros(n + 1); A[0] = 1
    Ed = np.zeros(n); Ep = np.zeros(n)
    for t in range(n):
        age = x + t // 12
        an = anfixe if anfixe > 0 else min(2027 + t // 12, 2060)
        q = min(qa[min(age, 120), an - 2008] * cmaut, 1)            # SAS : [min(age,120)+1, an-2007]
        qm = 1 - (1 - q) ** (1 / 12)
        im1 = 1 - (1 - min(idem[age] * cinc, 1)) ** (1 / 12)
        im2 = 1 - (1 - min(idp[age] * cinc, 1)) ** (1 / 12)
        so = qm + im1 + im2
        if so > 1: qm, im1, im2 = qm / so, im1 / so, im2 / so
        Ed[t] = A[t] * im1; Ep[t] = A[t] * im2
        A[t + 1] = A[t] * (1 - qm) - Ed[t] - Ep[t]
    v = (1 + taux) ** (-1 / 12)
    vk = v ** np.arange(613)[:, None]
    CWd = np.cumsum(Sd * vk, axis=0); CWp = np.cumsum(Sp * vk, axis=0)
    vap = dur = 0.0
    for t in range(n):
        tau = t + 1
        col = min(max(x + tau // 12, 60), 110) - 60                  # SAS : ... - 59
        dur += Ed[t] * Sd[:612, col].sum() + Ep[t] * Sp[:612, col].sum()
        if tau > carence:
            kmax = 612 if horizon <= 0 else min(612, horizon - tau - 1)
            if kmax >= franchise:
                if franchise > 0:
                    wd = CWd[kmax, col] - CWd[franchise - 1, col]    # SAS : CW[kmax+1] - CW[franchise]
                    wp = CWp[kmax, col] - CWp[franchise - 1, col]
                else:
                    wd, wp = CWd[kmax, col], CWp[kmax, col]
                vap += rente * v ** tau * (Ed[t] * wd + Ep[t] * wp)
    annuite = sum(A[12 * y] * (1 + taux) ** -y for y in range(n // 12 + 1))
    return np.array([x, s, taux, vap, annuite, vap / annuite, A[:n].sum() / 12, dur / 12, Ed.sum(), Ep.sum()], dtype=object)

if __name__ == "__main__":
    ecart_max = 0
    for (x, s, kw) in [(60, "F", {}), (60, "H", {}), (80, "F", {}), (50, "H", {}),
                       (65, "F", dict(taux=0.03, franchise=0, carence=0, horizon=240)),
                       (70, "H", dict(choc_inc=1.2, choc_mort_dep=0.8, franchise=6, carence=36))]:
        p = dict(taux=0.01, franchise=3, carence=12, horizon=None, choc_inc=1, choc_mort_aut=1, choc_mort_dep=1); p.update(kw)
        ref = m.tarifer(x, s, taux=p["taux"], franchise=p["franchise"], carence=p["carence"], horizon=p["horizon"],
                        choc_inc=p["choc_inc"], choc_mort_aut=p["choc_mort_aut"], choc_mort_dep=p["choc_mort_dep"])
        sas = tarifer_sas(x, s, p["taux"], 1000, p["franchise"], p["carence"], p["horizon"] or 0,
                          p["choc_inc"], p["choc_mort_aut"], p["choc_mort_dep"], 0)
        e = abs(sas[3] - ref["prime_unique"]) + abs(sas[5] - ref["prime_annuelle"]) + abs(sas[7] - ref["esperance_dependance"])
        ecart_max = max(ecart_max, e)
        print(x, s, kw, "réf", round(ref["prime_annuelle"], 4), "SAS", round(sas[5], 4), "écart", e)
    print("écart maximal :", ecart_max)

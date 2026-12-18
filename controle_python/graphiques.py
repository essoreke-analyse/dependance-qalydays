"""Graphiques du README, tracés à partir des résultats (identiques en SAS et en Python)."""
import os
import pandas as pd, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import FuncFormatter

ICI = os.path.dirname(os.path.abspath(__file__))
R = os.path.join(ICI, "..", "resultats_attendus"); G = os.path.join(ICI, "..", "graphiques")
COUL = {"Femme": "#257de0", "Homme": "#f47230"}
TXT, TXT2, GRILLE = "#191919", "#666666", "#e6e6e6"
plt.rcParams.update({"font.family": "DejaVu Sans", "font.size": 10, "axes.edgecolor": GRILLE, "axes.labelcolor": TXT2,
                     "xtick.color": TXT2, "ytick.color": TXT2, "axes.spines.top": False, "axes.spines.right": False})
euros = FuncFormatter(lambda v, _: f"{v:,.0f} €".replace(",", "\u202f"))

def titre(fig, t, st):
    fig.text(0.01, 0.97, t, fontsize=12.5, weight="bold", color=TXT, va="top")
    fig.text(0.01, 0.905, st, fontsize=9.5, color=TXT2, va="top")

# 1. Prime annuelle selon l'âge
p = pd.read_csv(f"{R}/primes.csv")
fig, ax = plt.subplots(figsize=(8, 4.4)); fig.subplots_adjust(top=0.8, left=0.1, right=0.86, bottom=0.13)
for s, d in p.groupby("sexe"):
    ax.plot(d.age, d.prime_annuelle, color=COUL[s], lw=2)
    ax.annotate(f"{s}\n{d.prime_annuelle.iloc[-1]:,.0f} €".replace(",", "\u202f"), (d.age.iloc[-1], d.prime_annuelle.iloc[-1]),
                xytext=(6, 0), textcoords="offset points", va="center", color=TXT, fontsize=9.5)
ax.yaxis.set_major_formatter(euros); ax.grid(axis="y", color=GRILLE); ax.set_xlabel("Âge à la souscription")
ax.set_ylim(0, None)
titre(fig, "Prime pure annuelle selon l'âge de souscription",
      "Rente de 1 000 € par mois à vie en cas de dépendance · taux 1 % · franchise 3 mois · carence 1 an")
fig.savefig(f"{G}/prime_par_age.png", dpi=160); plt.close(fig)

# 2. Effet de chaque correction
d = pd.read_csv(f"{R}/decomposition.csv")
fig, axes = plt.subplots(1, 2, figsize=(10, 4.9), sharey=True); fig.subplots_adjust(top=0.76, left=0.33, right=0.98, bottom=0.08, wspace=0.2)
libs = d.drop_duplicates("etape").sort_values("etape").libelle.tolist()
for ax, age in zip(axes, (65, 80)):
    sub = d[d.age == age]
    for i, (s, off) in enumerate((("Femme", -0.2), ("Homme", 0.2))):  # femme au-dessus
        v = sub[sub.sexe == s].sort_values("etape").valeur.to_numpy()
        y = [k + off for k in range(len(v))]
        ax.barh(y, v, height=0.38, color=COUL[s], label=s)
        for yy, vv in zip(y, v):
            ax.text(vv + 300, yy, f"{vv:,.0f} €".replace(",", "\u202f"), va="center", fontsize=8, color=TXT)
    ax.set_title(f"Personne autonome à {age} ans", fontsize=10, color=TXT, loc="left")
    ax.set_axisbelow(True); ax.xaxis.set_major_formatter(euros); ax.grid(axis="x", color=GRILLE)
    ax.xaxis.set_major_locator(matplotlib.ticker.MaxNLocator(4))
    ax.set_xlim(0, sub.valeur.max() * 1.25); ax.tick_params(axis="x", labelsize=8)
axes[0].set_yticks(range(len(libs))); axes[0].set_yticklabels(libs, fontsize=9)
axes[0].invert_yaxis()
fig.legend(*axes[0].get_legend_handles_labels(), frameon=False, loc="upper right", bbox_to_anchor=(0.98, 0.97), ncol=2)
titre(fig, "De la méthode du mémoire au modèle corrigé, une correction à la fois",
      "Valeur actuelle d'une rente de 12 000 € par an en cas de dépendance · taux 3 %")
fig.savefig(f"{G}/effet_des_corrections.png", dpi=160); plt.close(fig)

# 3. Sensibilités à 60 ans
s = pd.read_csv(f"{R}/sensibilites_ecarts.csv"); s = s[s.scenario > 1]
ordre = s.groupby("libelle").ecart.apply(lambda e: e.abs().max()).sort_values().index.tolist()
fig, ax = plt.subplots(figsize=(8.5, 5.2)); fig.subplots_adjust(top=0.84, left=0.33, right=0.95, bottom=0.08)
for sexe, off in (("Femme", 0.2), ("Homme", -0.2)):
    v = s[s.sexe == sexe].set_index("libelle").ecart.reindex(ordre)
    y = [k + off for k in range(len(ordre))]
    ax.barh(y, v * 100, height=0.38, color=COUL[sexe], label=sexe)
for k, lib in enumerate(ordre):
    e = s[(s.libelle == lib)].ecart
    ax.text(max(e.max(), 0) * 100 + 0.8, k, f"{e.max():+.0%}".replace("%", " %"), va="center", fontsize=8, color=TXT2) if e.max() > 0 else \
    ax.text(min(e.min(), 0) * 100 - 0.8, k, f"{e.min():+.0%}".replace("%", " %"), va="center", ha="right", fontsize=8, color=TXT2)
ax.axvline(0, color=TXT2, lw=0.8); ax.set_yticks(range(len(ordre))); ax.set_yticklabels(ordre, fontsize=9)
ax.xaxis.set_major_formatter(FuncFormatter(lambda v, _: f"{v:+.0f} %")); ax.grid(axis="x", color=GRILLE)
ax.set_axisbelow(True); ax.set_xlim(-30, 40); ax.legend(frameon=False, loc="lower right")
titre(fig, "Sensibilité de la prime annuelle à 60 ans", "Écart par rapport au scénario central (526 € femme, 393 € homme)")
fig.savefig(f"{G}/sensibilites.png", dpi=160); plt.close(fig)
print("ok")

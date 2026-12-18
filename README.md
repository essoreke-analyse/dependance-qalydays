# Tarifer une rente dépendance avec les lois QalyDays (SAS IML)

Combien un assureur doit-il demander chaque année à une personne autonome pour lui garantir une rente de 1 000 € par mois, à vie, si elle devient dépendante ? Ce projet répond à cette question avec les lois françaises de perte d'autonomie QalyDays, dans un modèle multi-états programmé en SAS IML.

C'est la version 2 de mon mémoire de Master 2 MBFA (IRA, Le Mans Université, 2024). J'ai repris le travail, retrouvé six problèmes de méthode, et mesuré l'effet de chacun.

## Ce qu'il faut retenir

- **Prime pure annuelle à 60 ans : 526 € pour une femme, 393 € pour un homme**, pour une rente de 1 000 € par mois (taux 1 %, franchise de 3 mois, carence d'un an).
- **La mortalité en dépendance est l'hypothèse qui pèse le plus** : la baisser de 20 % augmente la prime de 27 % (femme) à 31 % (homme), davantage qu'un choc de 20 % sur l'incidence.
- **La méthode du mémoire de 2024 surestimait fortement le coût aux grands âges et le sous-estimait aux âges jeunes** : pour une femme autonome à 80 ans, 30 881 € contre 10 224 € avec le modèle corrigé ; à 65 ans, 2 160 € contre 9 627 €.
- **Les résultats du mémoire sont reproduits au centime près** (47 666,615 € pour une femme de 80 ans), ce qui valide la lecture de l'ancienne méthode avant de la corriger.

Le rapport produit par SAS est consultable ici : [rapport_dependance_v2.pdf](rapport/rapport_dependance_v2.pdf).

![Prime pure annuelle selon l'âge](graphiques/prime_par_age.png)

## Les données

Les lois du groupe de travail QalyDays (Guibert, Planchet et Schwarzinger, Bulletin français d'actuariat, 2018), construites à partir des bases nationales d'hospitalisation (PMSI) :

| Loi | Contenu | Pas |
|---|---|---|
| Incidence | Probabilité d'entrer en dépendance, par âge (50 à 100 ans), sexe et cause (démence, physique, toutes causes) | annuel |
| Survie sans dépendance | Probabilité de décès des personnes autonomes, par âge (0 à 120 ans) et année (2008 à 2060) | annuel |
| Survie en dépendance | Probabilité de décès selon l'âge d'entrée (60 à 110 ans) et l'ancienneté en dépendance (0 à 611 mois), par sexe et cause | mensuel |

Les données ne sont pas publiées dans ce dépôt : elles m'ont été fournies dans le cadre du master.

## Ce que corrige cette version

En comparant les matrices imprimées dans le mémoire aux fichiers de données, j'ai retrouvé l'origine de chaque probabilité.

| # | Mémoire de 2024 | Constat | Correction |
|---|---|---|---|
| 1 | Un état « dépendance totale » en plus de la démence et de la dépendance physique | L'incidence « toutes causes » est exactement la somme démence + physique, à tous les âges : les entrées étaient comptées deux fois | Quatre états : autonome, démence, physique, décès. La table toutes causes sert de contrôle |
| 2 | Mortalité des autonomes de 0,21 %, identique à tous les âges | C'est la valeur de l'âge 0 en 2024 : le code lisait la première ligne de la table | Mortalité selon l'âge réel et l'année (1,56 % pour une femme de 80 ans en 2024) |
| 3 | Mortalité en dépendance de 7,5 % par an (démence, femme de 80 ans) | 7,5 % est le taux du premier mois ; sur la première année, la mortalité est de 28,7 % | Mortalité mensuelle selon l'ancienneté en dépendance |
| 4 | Matrice de l'âge de départ appliquée pendant 20 ans | Une personne de 65 ans gardait ses risques de 65 ans jusqu'à 85 ans | Probabilités recalculées chaque mois avec l'âge |
| 5 | Horizon de 20 ans | Une rente dépendance est viagère | Projection jusqu'à 121 ans |
| 6 | Calcul d'un coût, sans tarif | Un assureur a besoin d'une cotisation | Prime unique et prime annuelle, avec franchise et délai de carence |

![Effet de chaque correction](graphiques/effet_des_corrections.png)

Les corrections jouent dans des sens opposés : les trois premières faisaient monter le coût, les deux suivantes le faisaient baisser. Les résultats du mémoire semblaient donc plausibles, alors qu'ils ne l'étaient pas.

## Le modèle

- **États** : autonome, dépendant par démence, dépendant physique, décédé. Pas de retour vers l'autonomie, comme dans la définition des assureurs (dépendance consolidée).
- **Pas de temps** : mensuel. Souscription le 1er janvier 2027 à un âge entier, de 50 à 80 ans.
- **Autonomes** : chaque mois, les probabilités annuelles d'incidence et de décès de l'âge atteint (et de l'année atteinte, pour la mortalité) sont converties en probabilités mensuelles, `1 - (1 - q)^(1/12)`.
- **Dépendants** : une fois entrés, ils suivent la loi de survie de leur cause, de leur âge d'entrée et de leur ancienneté.
- **Produit** : rente de 1 000 € versée au début de chaque mois de dépendance, à partir du 4e mois (franchise de 3 mois), tant que l'assuré est en vie. Aucune garantie si la dépendance survient pendant les 12 premiers mois (carence).
- **Cotisation** : annuelle, payée d'avance tant que l'assuré est autonome.
- **Prime pure annuelle** = valeur actuelle des rentes ÷ valeur actuelle des cotisations, au taux technique de 1 %.

## Contrôles

| Contrôle | Résultat |
|---|---|
| Incidence toutes causes = démence + physique | écart maximal de 2 × 10⁻¹⁶ (arrondi machine) |
| Espérance de vie à 60 ans, table des autonomes 2024 figée | 28,8 ans (femme), 24,3 ans (homme), contre 27,9 et 23,7 ans pour l'ensemble de la population en 2023 selon l'INSEE. L'écart est attendu : le modèle part de personnes autonomes à 60 ans |
| Probabilité d'entrer un jour en dépendance par démence, depuis 60 ans | 46 % (femme), 31 % (homme), contre 42,6 % et 33,3 % dans Guibert et al. (2018) |
| Reproduction du mémoire | 47 666,615 € (femme, 80 ans), 37 453,445 € (homme, 80 ans), 3 242,525 € (femme, 65 ans) |
| Code SAS IML retranscrit ligne à ligne en Python | écart inférieur à 10⁻⁹ € avec le modèle de contrôle |

## Sensibilités

![Sensibilités à 60 ans](graphiques/sensibilites.png)

La prime est d'abord sensible à la durée passée en dépendance (mortalité des dépendants), puis à l'incidence et au taux technique. La mortalité des autonomes et le délai de carence pèsent peu.

## Résultats de référence

| Âge | Prime annuelle femme | Prime annuelle homme | Espérance de vie en dépendance (femme / homme) |
|---|---|---|---|
| 50 ans | 385 € | 288 € | 1,57 / 1,05 an |
| 60 ans | 526 € | 393 € | 1,54 / 1,01 an |
| 70 ans | 756 € | 563 € | 1,46 / 0,95 an |
| 80 ans | 940 € | 689 € | 1,14 / 0,72 an |

Toutes les valeurs sont dans `resultats_attendus/`. Le programme SAS doit retrouver les mêmes.

## Limites

- **Prime pure** : sans frais, marge ni revalorisation de la rente.
- **Une seule cause par dépendant** : le passage de la démence à une dépendance physique n'est pas modélisé, faute de loi dans les données.
- **Âges extrêmes** : pour une entrée en dépendance avant 60 ans, la loi de survie de 60 ans est utilisée ; au-delà de 100 ans, l'incidence de 100 ans ; après 2060, la mortalité de 2060.
- **Approximation mensuelle** : les risques concurrents (décès, démence, dépendance physique) sont convertis séparément en taux mensuels, ce qui est précis tant que les taux restent faibles.
- **Pas de sélection médicale à la souscription** ni d'antisélection : un assureur ajusterait les lois.

## Exécuter le programme sur SAS OnDemand for Academics

1. Dans « Fichiers (Accueil) », créer le dossier `dependance` avec deux sous-dossiers `donnees` et `sorties`.
2. Déposer dans `donnees` les 11 fichiers CSV :
   - `table_dem.csv`, `table_dp.csv`, `table_dem_dp.csv` ;
   - `stat_dc_dem_dp_2_qmAjuste_F.csv`, `stat_dc_dem_dp_2_qmAjuste_H.csv` ;
   - `dem_2_F_qMensuelsAjustesP.csv`, `dem_2_M_qMensuelsAjustesP.csv`, `dp_2_F_qMensuelsAjustesP.csv`, `dp_2_M_qMensuelsAjustesP.csv`, `dem_dp_2_F_qMensuelsAjustesP.csv`, `dem_dp_2_M_qMensuelsAjustesP.csv`.
3. Ouvrir `sas/dependance_v2.sas` et le lancer en entier.
4. Résultats dans `sorties` : cinq fichiers CSV et le rapport `rapport_dependance_v2.pdf`.

Les hypothèses du produit (taux, rente, franchise, carence) se changent en haut du programme.

## Structure

```
sas/dependance_v2.sas            programme principal (lecture, modèle, primes, contrôles, sensibilités, rapport)
rapport/rapport_dependance_v2.pdf  rapport PDF produit par SAS OnDemand for Academics
controle_python/                 modèle de contrôle et transcription du code SAS, pour vérifier les calculs
resultats_attendus/              valeurs que le programme SAS doit retrouver
graphiques/                      graphiques de ce README
```

## Références

- Guibert Q., Planchet F., Schwarzinger M. (2018), « Mesure du risque de perte d'autonomie totale en France métropolitaine », *Bulletin français d'actuariat*, vol. 18, n° 35.
- Schwarzinger M. (2018), « Étude QalyDays : données source et retraitements pour l'étude du risque de perte d'autonomie », *Bulletin français d'actuariat*, vol. 18, n° 35.
- Dupourqué E., Planchet F., Sator N. (dir.) (2019), *Actuarial Aspects of Long-Term Care*, Springer.
- INSEE, Espérance de vie à divers âges, données annuelles.

/*============================================================================
  Valorisation et tarification d'une rente dépendance avec les lois QalyDays
  Version 2 du mémoire de Master 2 MBFA (IRA, Le Mans Université, 2024)
  Auteure : Essoréké KIHEOU

  Ce programme :
    1. lit les lois QalyDays (incidence, survie sans dépendance, survie en dépendance) ;
    2. reproduit les résultats du mémoire de 2024, pour valider la lecture de la méthode ;
    3. mesure l'effet de chaque correction apportée à cette méthode ;
    4. calcule la prime pure d'une rente dépendance viagère, par âge et par sexe ;
    5. contrôle le modèle et teste sa sensibilité aux hypothèses ;
    6. exporte les résultats (CSV) et produit un rapport PDF avec les graphiques.

  Modèle de la version 2 :
    - états : autonome, dépendant par démence, dépendant physique, décédé.
      La table « dem_dp » (toutes causes) est égale à démence + physique :
      elle sert de contrôle et ne constitue pas un état supplémentaire ;
    - pas de temps mensuel, souscription le 1er janvier 2027 ;
    - mortalité des autonomes selon l'âge et l'année (table prospective) ;
    - mortalité en dépendance selon l'âge d'entrée et l'ancienneté (en mois) ;
    - pas de retour vers l'autonomie (hypothèse du mémoire) ;
    - rente versée jusqu'au décès, avec franchise et délai de carence ;
    - cotisation annuelle payée d'avance tant que l'assuré est autonome.

  Pour l'exécuter sur SAS OnDemand for Academics :
    - créer le dossier « dependance » dans « Fichiers (Accueil) »,
      avec deux sous-dossiers « donnees » et « sorties » ;
    - déposer dans « donnees » les 11 fichiers CSV listés dans le README ;
    - lancer le programme en entier (F3).
============================================================================*/

options nodate nonumber validvarname=v7;

%let chemin   = /home/&sysuserid/dependance;
%let donnees  = &chemin/donnees;
%let sorties  = &chemin/sorties;

/* Hypothèses du produit (scénario central) */
%let annee_depart = 2027;   /* année de souscription                          */
%let taux         = 0.01;   /* taux technique annuel                          */
%let rente        = 1000;   /* rente mensuelle versée en cas de dépendance (€) */
%let franchise    = 3;      /* mois de dépendance non indemnisés              */
%let carence      = 12;     /* mois après souscription sans garantie          */


/*----------------------------------------------------------------------------
  1. Lecture des données
----------------------------------------------------------------------------*/

/* Incidence : probabilité annuelle d'entrer en dépendance, par âge et par sexe */
%macro lire_incidence(cause);
  data inc_&cause;
    infile "&donnees/table_&cause..csv" dlm=',' dsd firstobs=2 truncover;
    input id :$8. age sexe :$1. taux;
    drop id;
  run;
  data inc_&cause._f inc_&cause._h;
    set inc_&cause;
    if sexe = "F" then output inc_&cause._f;
    else if sexe = "M" then output inc_&cause._h;
    keep age taux;
  run;
%mend;
%lire_incidence(dem);
%lire_incidence(dp);
%lire_incidence(dem_dp);

/* Tables larges séparées par des points-virgules, avec une virgule décimale
   et parfois une notation scientifique (ex. 9,80e-05) : lecture en texte,
   puis conversion. */
%macro lire_large(fichier, sortie, nvar);
  data &sortie;
    infile "&donnees/&fichier" dlm=';' dsd firstobs=2 truncover lrecl=32767;
    length _c1-_c&nvar $40;
    array _c{&nvar} $ _c1-_c&nvar;
    array v{&nvar} v1-v&nvar;
    input (_c1-_c&nvar) (:$40.);
    do _j = 1 to &nvar;
      v{_j} = input(translate(compress(_c{_j}, '0D'x), '.', ','), best32.);
    end;
    keep v1-v&nvar;
  run;
%mend;

/* Survie sans dépendance : q annuels, âges 0 à 120 en lignes, années 2008 à 2060 en colonnes */
%lire_large(stat_dc_dem_dp_2_qmAjuste_F.csv, qaut_f, 53);
%lire_large(stat_dc_dem_dp_2_qmAjuste_H.csv, qaut_h, 53);

/* Survie en dépendance : q mensuels, ancienneté 0 à 611 mois en lignes, âge d'entrée 60 à 110 en colonnes */
%lire_large(dem_2_F_qMensuelsAjustesP.csv,    qdem_f, 51);
%lire_large(dem_2_M_qMensuelsAjustesP.csv,    qdem_h, 51);
%lire_large(dp_2_F_qMensuelsAjustesP.csv,     qdp_f,  51);
%lire_large(dp_2_M_qMensuelsAjustesP.csv,     qdp_h,  51);
%lire_large(dem_dp_2_F_qMensuelsAjustesP.csv, qtot_f, 51);
%lire_large(dem_dp_2_M_qMensuelsAjustesP.csv, qtot_h, 51);


/*----------------------------------------------------------------------------
  2. Calculs en SAS IML
----------------------------------------------------------------------------*/
proc iml;

  /* --- Chargement des tables en matrices --- */
  start vecteur_incidence(m);
    /* vecteur des âges 0 à 121 (indice = âge + 1) ; au-delà de 100 ans, valeur de 100 ans */
    v = j(122, 1, 0);
    v[m[, 1] + 1] = m[, 2];
    v[(max(m[, 1]) + 2):122] = m[nrow(m), 2];
    return(v);
  finish;

  use inc_dem_f;    read all var {age taux} into m; close inc_dem_f;    INCD_F = vecteur_incidence(m);
  use inc_dem_h;    read all var {age taux} into m; close inc_dem_h;    INCD_H = vecteur_incidence(m);
  use inc_dp_f;     read all var {age taux} into m; close inc_dp_f;     INCP_F = vecteur_incidence(m);
  use inc_dp_h;     read all var {age taux} into m; close inc_dp_h;     INCP_H = vecteur_incidence(m);
  use inc_dem_dp_f; read all var {age taux} into m; close inc_dem_dp_f; INCT_F = vecteur_incidence(m);
  use inc_dem_dp_h; read all var {age taux} into m; close inc_dem_dp_h; INCT_H = vecteur_incidence(m);

  use qaut_f; read all var _num_ into QAUT_F; close qaut_f;
  use qaut_h; read all var _num_ into QAUT_H; close qaut_h;
  use qdem_f; read all var _num_ into QDEM_F; close qdem_f;
  use qdem_h; read all var _num_ into QDEM_H; close qdem_h;
  use qdp_f;  read all var _num_ into QDP_F;  close qdp_f;
  use qdp_h;  read all var _num_ into QDP_H;  close qdp_h;
  use qtot_f; read all var _num_ into QTOT_F; close qtot_f;
  use qtot_h; read all var _num_ into QTOT_H; close qtot_h;

  /* --- Contrôle 1 : l'incidence toutes causes est la somme démence + physique --- */
  ecart_incidence = max(abs(INCD_F + INCP_F - INCT_F) // abs(INCD_H + INCP_H - INCT_H));
  print "Écart maximal entre dem_dp et dem + dp (doit être proche de 0) :" ecart_incidence;

  /* --- Survie en dépendance : S[k+1, a] = probabilité d'être en vie k mois après l'entrée --- */
  start survie(q, choc);
    qq = (q # choc) >< 1;
    n = nrow(qq);
    S = j(n + 1, ncol(qq), 1);
    do k = 1 to n;
      S[k + 1, ] = S[k, ] # (1 - qq[k, ]);
    end;
    return(S);
  finish;

  /*--------------------------------------------------------------------------
    Modèle de la version 2.
    x : âge de souscription ; s : 1 = femme, 2 = homme ;
    horizon : dernier mois de prestation (0 = viager) ;
    cinc, cmaut, cmdep : chocs multiplicatifs sur l'incidence, la mortalité
    des autonomes et la mortalité en dépendance (1 = scénario central) ;
    anfixe : année de la table des autonomes figée (0 = table prospective).
    Résultat : âge, sexe, taux, prime unique, annuité des cotisations,
    prime annuelle, espérance de vie autonome, espérance de vie en dépendance,
    probabilité d'entrer en démence, probabilité d'entrer en dépendance physique.
  --------------------------------------------------------------------------*/
  start tarifer(x, s, taux, rente, franchise, carence, horizon, cinc, cmaut, cmdep, anfixe)
        global(INCD_F, INCD_H, INCP_F, INCP_H, QAUT_F, QAUT_H, QDEM_F, QDEM_H, QDP_F, QDP_H);

    if s = 1 then do; idem = INCD_F; idp = INCP_F; qa = QAUT_F; Sd = survie(QDEM_F, cmdep); Sp = survie(QDP_F, cmdep); end;
    else          do; idem = INCD_H; idp = INCP_H; qa = QAUT_H; Sd = survie(QDEM_H, cmdep); Sp = survie(QDP_H, cmdep); end;

    /* Projection mensuelle des autonomes et des entrées en dépendance */
    n  = (121 - x) * 12;
    A  = j(n + 1, 1, 0);  A[1] = 1;
    Ed = j(n, 1, 0);
    Ep = j(n, 1, 0);
    do t = 0 to n - 1;
      age = x + floor(t / 12);
      if anfixe > 0 then an = anfixe; else an = min(&annee_depart + floor(t / 12), 2060);
      q   = min(qa[min(age, 120) + 1, an - 2007] * cmaut, 1);
      qm  = 1 - (1 - q) ## (1 / 12);
      im1 = 1 - (1 - min(idem[age + 1] * cinc, 1)) ## (1 / 12);
      im2 = 1 - (1 - min(idp[age + 1]  * cinc, 1)) ## (1 / 12);
      sortie = qm + im1 + im2;
      if sortie > 1 then do; qm = qm / sortie; im1 = im1 / sortie; im2 = im2 / sortie; end;
      Ed[t + 1] = A[t + 1] * im1;
      Ep[t + 1] = A[t + 1] * im2;
      A[t + 2]  = A[t + 1] * (1 - qm) - Ed[t + 1] - Ep[t + 1];
    end;

    /* Valeurs actuelles cumulées de la survie en dépendance (actualisation mensuelle) */
    v   = (1 + taux) ## (-1 / 12);
    vk  = v ## (0:612)`;
    CWd = Sd # vk;
    CWp = Sp # vk;
    do k = 2 to 613;
      CWd[k, ] = CWd[k - 1, ] + CWd[k, ];
      CWp[k, ] = CWp[k - 1, ] + CWp[k, ];
    end;

    /* Prestations : entrée à la fin du mois t, soit à l'instant tau = t + 1 */
    vap = 0;
    dur = 0;
    do t = 0 to n - 1;
      tau = t + 1;
      col = min(max(x + floor(tau / 12), 60), 110) - 59;
      dur = dur + Ed[t + 1] * sum(Sd[1:612, col]) + Ep[t + 1] * sum(Sp[1:612, col]);
      if tau > carence then do;
        kmax = 612;
        if horizon > 0 then kmax = min(612, horizon - tau - 1);
        if kmax >= franchise then do;
          if franchise > 0 then do;
            wd = CWd[kmax + 1, col] - CWd[franchise, col];
            wp = CWp[kmax + 1, col] - CWp[franchise, col];
          end;
          else do;
            wd = CWd[kmax + 1, col];
            wp = CWp[kmax + 1, col];
          end;
          vap = vap + rente * v ## tau * (Ed[t + 1] * wd + Ep[t + 1] * wp);
        end;
      end;
    end;

    /* Cotisations : payées au début de chaque année, tant que l'assuré est autonome */
    annuite = 0;
    do y = 0 to floor(n / 12);
      annuite = annuite + A[12 * y + 1] * (1 + taux) ## (-y);
    end;

    return( x || s || taux || vap || annuite || vap / annuite
            || sum(A[1:n]) / 12 || dur / 12 || sum(Ed) || sum(Ep) );
  finish;

  /*--------------------------------------------------------------------------
    Méthode du mémoire et étapes de correction (matrice annuelle constante).
    etape 0 : méthode du mémoire (état « dépendance totale » en plus,
              mortalité des autonomes lue à l'âge 0, mortalité en dépendance
              du premier mois prise comme annuelle) ;
    etape 1 : quatre états (suppression du double comptage) ;
    etape 2 : mortalité des autonomes à l'âge réel (année de départ) ;
    etape 3 : mortalité en dépendance sur une vraie première année.
    c : coûts annuels de la démence, de la dépendance physique et de la
        dépendance totale.
  --------------------------------------------------------------------------*/
  start markov(x, s, etape, r, nb_ans, c)
        global(INCD_F, INCD_H, INCP_F, INCP_H, INCT_F, INCT_H, QAUT_F, QAUT_H,
               QDEM_F, QDEM_H, QDP_F, QDP_H, QTOT_F, QTOT_H);
    if s = 1 then do; idem = INCD_F[x + 1]; idp = INCP_F[x + 1]; itot = INCT_F[x + 1]; qa = QAUT_F; qd = QDEM_F; qp = QDP_F; qt = QTOT_F; end;
    else          do; idem = INCD_H[x + 1]; idp = INCP_H[x + 1]; itot = INCT_H[x + 1]; qa = QAUT_H; qd = QDEM_H; qp = QDP_H; qt = QTOT_H; end;
    col = min(max(x, 60), 110) - 59;

    if etape < 2 then q_aut = qa[1, 2024 - 2007];
    else q_aut = qa[x + 1, &annee_depart - 2007];

    if etape < 3 then do; md = qd[1, col]; mp = qp[1, col]; mt = qt[1, col]; end;
    else do;
      md = 1 - exp(sum(log(1 - qd[1:12, col])));
      mp = 1 - exp(sum(log(1 - qp[1:12, col])));
      mt = 1 - exp(sum(log(1 - qt[1:12, col])));
    end;

    if etape = 0 then do;
      P = ( (1 - idem - idp - itot - q_aut) || idem || idp || itot || q_aut ) //
          ( 0 || (1 - itot - md) || 0 || itot || md ) //
          ( 0 || 0 || (1 - itot - mp) || itot || mp ) //
          ( 0 || 0 || 0 || (1 - mt) || mt ) //
          ( 0 || 0 || 0 || 0 || 1 );
      cout = 0 // c[1] // c[2] // c[3] // 0;
    end;
    else do;
      P = ( (1 - idem - idp - q_aut) || idem || idp || q_aut ) //
          ( 0 || (1 - md) || 0 || md ) //
          ( 0 || 0 || (1 - mp) || mp ) //
          ( 0 || 0 || 0 || 1 );
      cout = 0 // c[1] // c[2] // 0;
    end;

    e = j(1, nrow(P), 0);  e[1] = 1;
    valeur = 0;
    do t = 1 to nb_ans;
      e = e * P;
      valeur = valeur + (e * cout) / (1 + r) ## t;
    end;
    return(valeur);
  finish;

  /* --- 2.1 Reproduction des résultats du mémoire (taux 3 %, 20 ans) --- */
  couts_memoire = {12000, 18000, 24000};
  memoire = j(4, 3, .);
  i = 0;
  do x = 65 to 80 by 15;
    do s = 1 to 2;
      i = i + 1;
      memoire[i, ] = x || s || markov(x, s, 0, 0.03, 20, couts_memoire);
    end;
  end;
  create memoire from memoire[colname={"age" "sexe" "cout_actualise"}];
  append from memoire; close memoire;
  print "Reproduction du mémoire (attendu : F80 = 47 666,615 ; H80 = 37 453,445 ; F65 = 3 242,525)", memoire;

  /* --- 2.2 Effet de chaque correction (rente de 12 000 € par an, taux 3 %) --- */
  uniforme = {12000, 12000, 12000};
  decomposition = j(24, 4, .);
  i = 0;
  do x = 65 to 80 by 15;
    do s = 1 to 2;
      do etape = 0 to 3;
        i = i + 1;
        decomposition[i, ] = x || s || etape || markov(x, s, etape, 0.03, 20, uniforme);
      end;
      r4 = tarifer(x, s, 0.03, 1000, 0, 0, 240, 1, 1, 1, 0);
      r5 = tarifer(x, s, 0.03, 1000, 0, 0, 0,   1, 1, 1, 0);
      i = i + 1; decomposition[i, ] = x || s || 4 || r4[4];
      i = i + 1; decomposition[i, ] = x || s || 5 || r5[4];
    end;
  end;
  create decomposition from decomposition[colname={"age" "sexe" "etape" "valeur"}];
  append from decomposition; close decomposition;

  /* --- 2.3 Primes du scénario central, âges 50 à 80 --- */
  noms = {"age" "sexe" "taux" "prime_unique" "annuite" "prime_annuelle"
          "esp_autonome" "esp_dependance" "proba_demence" "proba_physique"};
  primes = j(62, 10, .);
  i = 0;
  do x = 50 to 80;
    do s = 1 to 2;
      i = i + 1;
      primes[i, ] = tarifer(x, s, &taux, &rente, &franchise, &carence, 0, 1, 1, 1, 0);
    end;
  end;
  create primes from primes[colname=noms];
  append from primes; close primes;

  /* --- 2.4 Contrôles : espérance de vie à 60 ans avec la table 2024 figée --- */
  controles = j(2, 10, .);
  do s = 1 to 2;
    controles[s, ] = tarifer(60, s, &taux, &rente, &franchise, &carence, 0, 1, 1, 1, 2024);
  end;
  create controles from controles[colname=noms];
  append from controles; close controles;

  /* --- 2.5 Sensibilités, à 60 ans --- */
  /* colonnes : taux, franchise, carence, choc incidence, choc mortalité autonomes, choc mortalité dépendance */
  scen = { 0.01   3 12 1   1   1  ,
           0.005  3 12 1   1   1  ,
           0.02   3 12 1   1   1  ,
           0.03   3 12 1   1   1  ,
           0.01   3 12 0.8 1   1  ,
           0.01   3 12 1.2 1   1  ,
           0.01   3 12 1   0.8 1  ,
           0.01   3 12 1   1.2 1  ,
           0.01   3 12 1   1   0.8,
           0.01   3 12 1   1   1.2,
           0.01   0 12 1   1   1  ,
           0.01   6 12 1   1   1  ,
           0.01   3  0 1   1   1  ,
           0.01   3 36 1   1   1  };
  sensibilites = j(2 * nrow(scen), 11, .);
  i = 0;
  do k = 1 to nrow(scen);
    do s = 1 to 2;
      i = i + 1;
      r = tarifer(60, s, scen[k, 1], &rente, scen[k, 2], scen[k, 3], 0, scen[k, 4], scen[k, 5], scen[k, 6], 0);
      sensibilites[i, ] = k || r;
    end;
  end;
  noms_s = "scenario" || noms;
  create sensibilites from sensibilites[colname=noms_s];
  append from sensibilites; close sensibilites;

quit;


/*----------------------------------------------------------------------------
  3. Mise en forme, exports et rapport
----------------------------------------------------------------------------*/
proc format;
  value sexe   1 = "Femme" 2 = "Homme";
  value etape  0 = "0. Méthode du mémoire"
               1 = "1. Suppression du double comptage"
               2 = "2. Mortalité des autonomes à l'âge réel"
               3 = "3. Mortalité en dépendance sur une vraie année"
               4 = "4. Modèle mensuel qui vieillit (20 ans)"
               5 = "5. Rente viagère (jusqu'au décès)";
  value scen   1 = "Scénario central"
               2 = "Taux technique 0,5 %"
               3 = "Taux technique 2 %"
               4 = "Taux technique 3 %"
               5 = "Incidence -20 %"
               6 = "Incidence +20 %"
               7 = "Mortalité des autonomes -20 %"
               8 = "Mortalité des autonomes +20 %"
               9 = "Mortalité en dépendance -20 %"
               10 = "Mortalité en dépendance +20 %"
               11 = "Sans franchise"
               12 = "Franchise de 6 mois"
               13 = "Sans délai de carence"
               14 = "Délai de carence de 3 ans";
run;

/* Libellé du sexe en clair pour les exports */
%macro libelle(table);
  data &table; set &table; length sexe_libelle $5; sexe_libelle = put(sexe, sexe.); run;
%mend;
%libelle(memoire);
%libelle(decomposition);
%libelle(primes);
%libelle(controles);
%libelle(sensibilites);

data controles; set controles; esp_totale = esp_autonome + esp_dependance; run;

/* Écart relatif de chaque scénario par rapport au scénario central */
proc sql;
  create table sensibilites_ecarts as
  select a.*, a.prime_annuelle / b.prime_annuelle - 1 as ecart
  from sensibilites as a inner join sensibilites(where=(scenario = 1)) as b
    on a.sexe = b.sexe
  order by a.scenario, a.sexe;
quit;

data parts; do part_femmes = 0.4, 0.5, 0.6; output; end; run;

/* Prime unisexe : depuis le 21 décembre 2012 (arrêt Test-Achats), un assureur
   ne peut plus tarifer selon le sexe. Le tarif unique dépend de la part de femmes
   dans le portefeuille : prime = engagements totaux / cotisations totales.     */
proc sql;
  create table primes_unisexe as
  select f.age, w.part_femmes,
         (w.part_femmes * f.prime_unique + (1 - w.part_femmes) * h.prime_unique)
       / (w.part_femmes * f.annuite      + (1 - w.part_femmes) * h.annuite) as prime_annuelle,
         f.prime_annuelle as prime_femme, h.prime_annuelle as prime_homme
  from primes as f, primes as h, parts as w
  where f.sexe = 1 and h.sexe = 2 and f.age = h.age
  order by f.age, w.part_femmes;
quit;

/* Exports CSV (valeurs brutes, sans format, pour Excel ou Power BI) */
%macro exporter(table);
  proc export data=&table outfile="&sorties/&table..csv" dbms=csv replace; run;
%mend;
%exporter(memoire);
%exporter(decomposition);
%exporter(primes);
%exporter(controles);
%exporter(sensibilites_ecarts);
%exporter(primes_unisexe);

/* Formats à la française pour le rapport : espace pour les milliers, virgule décimale */
proc format;
  picture eurfr (round) low-high = '000 000 009' (dig3sep=' ');
  picture eur3fr (round) low-high = '000 000 009,999' (mult=1000 decsep=',' dig3sep=' ');
  picture pct0fr (round) low-high = '009 %' (mult=100);
  picture dec2fr (round) low-high = '009,99' (mult=100 decsep=',');
  picture pctfr (round) low-high = '009,9 %' (mult=1000 decsep=',');
  picture ecartfr (round) low-<0 = '009 %' (prefix='-' mult=100)
                          0 = '0 %' (noedit)
                          0<-high = '009 %' (prefix='+' mult=100);
run;

/* Couleurs fixes par sexe : bleu pour les femmes, orange pour les hommes */
data couleurs;
  length id $4 value $5 linecolor fillcolor markercolor $8;
  id = "sexe";
  value = "Femme"; linecolor = "CX257DE0"; fillcolor = "CX257DE0"; markercolor = "CX257DE0"; output;
  value = "Homme"; linecolor = "CXF47230"; fillcolor = "CXF47230"; markercolor = "CXF47230"; output;
run;

ods graphics on / width=17cm height=10cm;
ods pdf file="&sorties/rapport_dependance_v2.pdf" style=htmlblue;
footnote j=l h=8pt "Source : lois QalyDays (Guibert, Planchet et Schwarzinger, 2018). Calculs : Essoréké KIHEOU.";

title "Rente dépendance de %sysfunc(putn(&rente, eurfr.)) € par mois : prime pure annuelle selon l'âge de souscription";
title2 "Taux technique %sysevalf(&taux * 100) %, franchise &franchise mois, carence &carence mois";
proc sgplot data=primes dattrmap=couleurs;
  format sexe sexe. prime_annuelle eurfr.;
  series x=age y=prime_annuelle / group=sexe attrid=sexe lineattrs=(thickness=3 pattern=solid) name="courbes";
  xaxis label="Âge à la souscription" values=(50 to 80 by 5) grid;
  yaxis label="Prime pure annuelle (€)" min=0 grid;
  keylegend "courbes" / title="" location=inside position=topleft across=1 noborder;
run;

ods graphics / height=12cm;
title "Effet de chaque correction sur la valeur de la rente";
title2 "Rente de 12 000 € par an en cas de dépendance, taux 3 %";
proc sgpanel data=decomposition dattrmap=couleurs;
  format sexe sexe. etape etape. valeur eurfr.;
  panelby age / columns=2 novarname headerattrs=(size=10pt) spacing=10;
  hbar etape / response=valeur group=sexe attrid=sexe groupdisplay=cluster
               datalabel datalabelattrs=(size=7pt) name="barres";
  rowaxis display=(nolabel) discreteorder=data valueattrs=(size=8pt);
  colaxis label="Valeur actuelle (€)" grid offsetmax=0.15;
  keylegend "barres" / title="" position=top noborder;
run;

ods graphics / height=11cm;
title "Sensibilité de la prime annuelle à 60 ans";
title2 "Écart par rapport au scénario central";
proc sgplot data=sensibilites_ecarts(where=(scenario > 1)) dattrmap=couleurs;
  format sexe sexe. scenario scen. ecart ecartfr.;
  hbar scenario / response=ecart group=sexe attrid=sexe groupdisplay=cluster
                  datalabel datalabelattrs=(size=7pt) name="barres";
  refline 0 / axis=x lineattrs=(color=gray);
  xaxis label="Écart de prime" grid offsetmin=0.08 offsetmax=0.08;
  yaxis display=(nolabel) discreteorder=data;
  keylegend "barres" / title="" position=bottom noborder;
run;

title "Résultats détaillés du scénario central";
title2;
proc print data=primes noobs label;
  var age sexe prime_unique prime_annuelle esp_autonome esp_dependance proba_demence proba_physique;
  format sexe sexe. prime_unique prime_annuelle eurfr. esp_autonome esp_dependance dec2fr.
         proba_demence proba_physique pctfr.;
  label age = "Âge" sexe = "Sexe" prime_unique = "Prime unique (€)" prime_annuelle = "Prime annuelle (€)"
        esp_autonome = "Années autonome" esp_dependance = "Années en dépendance"
        proba_demence = "Proba. démence" proba_physique = "Proba. dépendance physique";
run;

title "Prime unisexe selon la part de femmes dans le portefeuille";
title2 "Tarification selon le sexe interdite depuis le 21 décembre 2012 (arrêt Test-Achats)";
proc print data=primes_unisexe(where=(mod(age, 10) = 0)) noobs label;
  var age part_femmes prime_annuelle prime_femme prime_homme;
  format part_femmes pct0fr. prime_annuelle prime_femme prime_homme eurfr.;
  label age = "Âge" part_femmes = "Part de femmes" prime_annuelle = "Prime unisexe (€)"
        prime_femme = "Prime femme (€)" prime_homme = "Prime homme (€)";
run;
title2;

title "Contrôle : espérance de vie à 60 ans, table des autonomes 2024 figée";
proc print data=controles noobs label;
  var sexe esp_autonome esp_dependance esp_totale;
  format sexe sexe. esp_: dec2fr.;
  label sexe = "Sexe" esp_autonome = "Années autonome" esp_dependance = "Années en dépendance"
        esp_totale = "Espérance de vie totale";
run;

title "Reproduction des résultats du mémoire de 2024";
proc print data=memoire noobs label;
  var age sexe cout_actualise;
  format sexe sexe. cout_actualise eur3fr.;
  label age = "Âge" sexe = "Sexe" cout_actualise = "Coût actualisé (€)";
run;
ods pdf close;
title; footnote;

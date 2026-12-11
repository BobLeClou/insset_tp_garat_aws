# Dossier de preuves – TP Autoscaling AWS

Tests réalisés le **11 décembre 2026** sur le compte AWS Academy (région `us-east-1`),
sur l'infrastructure déployée par ce dépôt (`1-vpc`, `2-ami`, `3-autoscaling`).

* Site : `http://resto-alb-public-392292655.us-east-1.elb.amazonaws.com/`
* Netdata : `http://resto-alb-public-392292655.us-east-1.elb.amazonaws.com:8080/v1/`

> **Heures** : les sorties de commandes (`logs/`) sont en **UTC**. Les graphes CloudWatch et
> Netdata sont en **heure de Paris (UTC+1)**. Ex. : 10:11 UTC = 11:11 Paris.
> L'identifiant du compte AWS est masqué (`<ACCOUNT_ID>`) dans les logs.

## Synthèse

| # | Consigne | Preuve | Résultat |
|---|----------|--------|----------|
| 1 | VPC fonctionnel | [01-vpc](#1-vpc-fonctionnel) | ✅ 6 subnets sur 3 AZ, IGW, NAT, routes, bastion |
| 2 | Autoscaling + load balancer, `http` → site Resto | [02](#2-ami), [03](#3-load-balancer), [04](#4-auto-scaling-group), [06](#5-accès-http-site-et-netdata) | ✅ HTTP 200 via l'ALB, servi par nginx sur les instances privées |
| 3 | Netdata (AMI v2), `<DNS LB>:8080` → Netdata | [02](#2-ami), [06](#5-accès-http-site-et-netdata), [12](#5-accès-http-site-et-netdata) | ✅ AMI `resto-v2`, dashboard Netdata via le port 8080 du LB |
| 4 | Autoscaling fonctionnel, policies CloudWatch ≥ 20 % / < 20 % | [05](#4-auto-scaling-group), [08](#7-test-de-charge-scale-out-puis-scale-in), [30–32](#8-graphes-cloudwatch), [09](#9-historique-aws) | ✅ 1→2 instances sous charge, 2→1 au repos (2 fois) |
| + | Auto-réparation | [07](#6-auto-réparation) | ✅ Instance détruite remplacée en ~1 min 30 |
| 5 | c5.large + vegeta à 1 500 req/s | [10, 41–45](#10-partie-5-vegeta-à-1500-reqs-depuis-une-c5large) | ✅ 450 001 requêtes, 100 % de 200, p99 2,7 ms, scale-out 1→2 puis scale-in |
| 5 bis | ALB enregistré dans Backstage | [50](#11-enregistrement-de-lalb-dans-backstage) | ✅ `resource:default/garat-alb` dans `backstage.sandbox.ggops.com` |

---

## 1. VPC fonctionnel

VPC `insset-vpc` (10.0.0.0/16) : un subnet public et un subnet privé dans chacune des
3 zones de disponibilité. Les subnets publics sortent par l'internet gateway, les privés
par la NAT gateway. Le bastion (clé `vockey`) permet d'atteindre les instances privées en SSH.

![VPC](captures/01-vpc.png)

## 2. AMI

`resto-v1` : Ubuntu 24.04 + nginx sur le port 8080 + site `restaurant-landingpage` v1.0.0.
`resto-v2` : `resto-v1` + Netdata (port 19999) + `stress`. C'est l'AMI utilisée par l'ASG.

![AMI](captures/02-ami.png)

## 3. Load balancer

* Listener **:80** → target group `resto-http` (nginx **:8080**)
* Listener **:8080** → target group `resto-netdata` (Netdata **:19999**)
* Les instances n'acceptent le trafic web **que depuis le security group de l'ALB**,
  et le SSH que depuis le bastion.

![ALB](captures/03-alb.png)

## 4. Auto Scaling Group

ASG `resto-asg` : min 1 / max 2, dans les 3 subnets **privés**, health check `ELB`,
AMI `resto-v2`, monitoring détaillé (métriques à la minute).

![ASG](captures/04-asg.png)

Policies de scaling déclenchées par deux alarmes CloudWatch sur le CPU moyen du groupe :

| Alarme | Condition | Policy |
|--------|-----------|--------|
| `resto-cpu-high` | CPU moyen **≥ 20 %** pendant 2 × 60 s | `resto-scale-out` : **+1** instance |
| `resto-cpu-low`  | CPU moyen **< 20 %** pendant 2 × 60 s | `resto-scale-in` : **−1** instance |

![Policies et alarmes](captures/05-scaling.png)

## 5. Accès HTTP, site et Netdata

Le site répond `200` (servi par `nginx/1.24.0`), Netdata répond sur le port 8080 du load
balancer. `whoami.txt` indique l'instance qui a répondu. L'instance n'a **pas d'IP publique** :
elle n'est joignable qu'à travers le load balancer.

![HTTP](captures/06-http.png)

Site Restaurant via le load balancer (toutes les images, CSS et JS sont servis par nginx) :

![Site](captures/10-site-accueil.png)

<details><summary>Page complète</summary>

![Site complet](captures/11-site-page-complete.png)

</details>

Netdata via `<DNS LB>:8080`, instance au repos (CPU ≈ 2 %) :

![Netdata au repos](captures/12-netdata-repos.png)

## 6. Auto-réparation

L'unique instance est **terminée de force** (`ec2 terminate-instances`), comme lors d'une
panne. L'ASG la détecte, en lance une nouvelle, et le site revient sans intervention :

| UTC | Événement |
|-----|-----------|
| 10:04:42 | Instance `i-02a60c706a65bddd7` terminée → le site répond 502/503 |
| 10:05:45 | L'ASG détecte la panne et lance `i-0364f1515a60efc8b` |
| 10:06:18 | Site de nouveau en **HTTP 200**, servi par la nouvelle instance |

![Auto-réparation](captures/07-autoreparation.png)

## 7. Test de charge (scale-out puis scale-in)

`stress --cpu 1 --timeout 600` est lancé sur l'instance (via SSH par le bastion), soit
10 minutes de CPU à 100 %. Le suivi est relevé toutes les 20 secondes.

| UTC | Événement |
|-----|-----------|
| 10:06:49 | Lancement de `stress` |
| 10:09:21 | CPU moyen 99,5 % → `resto-cpu-high` passe en **ALARM** |
| 10:11:05 | La policy `resto-scale-out` passe la capacité de **1 à 2** |
| 10:12:17 | 2 instances en service et saines ; 10 requêtes réparties **5 / 5** entre `us-east-1b` et `us-east-1c` |
| 10:12 → 10:17 | CPU moyen ≈ 51 % : la charge est partagée entre 2 instances (100 % + ~3 %) |
| 10:16:49 | Fin de `stress` |
| 10:19:15 | CPU moyen 3,5 % → `resto-cpu-low` passe en **ALARM** |
| 10:20:03 | La policy `resto-scale-in` repasse la capacité de **2 à 1** |

![Test de charge](captures/08-test-de-charge.png)

Netdata pendant le test : le CPU de l'instance passe de ~0 % à **100 %** à 11:07 (heure de Paris) :

![Netdata CPU 100%](captures/20-netdata-cpu-100.png)

Netdata pendant le scale-out (même instance, toujours sous charge ; le load balancer garde
le navigateur sur la même instance grâce au cookie de session) :

![Netdata pendant le scale-out](captures/21-netdata-pendant-scale-out.png)

## 8. Graphes CloudWatch

Images générées par **CloudWatch** (`get-metric-widget-image`) sur l'ensemble de la matinée.
On y voit **deux tests de charge complets** : vers 10:38 (premier test, lors du déploiement)
et vers 11:07 (ce test), en heure de Paris.

CPU moyen du groupe : 100 % avec 1 instance, ≈ 50 % une fois la 2ᵉ ajoutée, puis retour
sous le seuil de 20 % :

![CloudWatch CPU](captures/30-cloudwatch-cpu.png)

Nombre d'instances : passage de 1 à 2 puis retour à 1, deux fois, toujours entre `min_size`
et `max_size` :

![CloudWatch instances](captures/31-cloudwatch-instances.png)

Cibles saines du load balancer : 2 cibles pendant les phases de scale-out. Le trou vers
11:05 correspond au test d'auto-réparation. Les pics rouges sont les nouvelles instances
pendant leur démarrage, avant qu'elles passent le health check.

![CloudWatch ALB](captures/32-cloudwatch-alb.png)

## 9. Historique AWS

Historique enregistré par AWS : changements d'état des alarmes, exécutions des policies
et activités de l'ASG.

![Historique](captures/09-historique-aws.png)

> L'exécution de `resto-scale-in` à 10:39 (heure de Paris) a eu lieu au repos, alors que le
> groupe était déjà à son minimum : AWS exécute la policy mais ne descend pas sous
> `min_size = 1`. C'est le comportement attendu.

## 10. Partie 5, vegeta à 1500 req/s depuis une c5.large

Une instance **c5.large** (2 vCPU), créée par [`4-load-test`](../4-load-test/main.tf) dans un
subnet public, bombarde le load balancer avec [vegeta](https://github.com/tsenart/vegeta)
à **1 500 requêtes par seconde pendant 300 s** (450 000 requêtes) :

```bash
echo "GET http://resto-alb-public-392292655.us-east-1.elb.amazonaws.com/" \
  | vegeta attack -rate=1500/s -duration=300s -max-body=0 \
  | tee results.bin | vegeta report -every=1s
```

> `-max-body=0` : vegeta ne garde pas le corps des réponses (20 Ko chacune). Sans cette option,
> le premier essai a rempli le disque de l'injecteur (5 Go) au bout de 166 s et s'est arrêté
> (log conservé : [`10-vegeta-essai1-disque-plein.txt`](logs/10-vegeta-essai1-disque-plein.txt)).
> Pour la même raison, le rapport affiche `Bytes In 0` : les octets ont bien été reçus, mais pas stockés.

### Résultat vegeta

| Mesure | Valeur |
|--------|--------|
| Requêtes envoyées | **450 001** en 5 min 00 s |
| Débit obtenu | **1 500 req/s** |
| Succès | **100 %** (450 001 × HTTP 200, aucune erreur) |
| Latence p50 / p90 / p99 | **1,7 ms / 2,0 ms / 2,7 ms** |
| Latence max | 207 ms (une seule requête, à T+240 s, au moment où la 2ᵉ instance rejoint l'ALB) |

### Réaction de l'autoscaling

| UTC | Événement |
|-----|-----------|
| 10:57:24 | Début de l'attaque, 1 instance |
| ~10:58 | CPU moyen ≈ 40 % (nginx sert 1 500 pages/s, ~61 Mbit/s en sortie) |
| 11:00:05 | `resto-cpu-high` en ALARM → **scale-out 1 → 2** |
| 11:01:17 | 2 instances en service et saines ; la charge est partagée, le CPU moyen redescend vers 20 % |
| 11:02:24 | Fin de l'attaque |
| 11:05:03 | `resto-cpu-low` en ALARM → **scale-in 2 → 1** |

![vegeta 1500 req/s](captures/10-vegeta-1500rps.png)

Latence de chaque requête pendant les 300 s (`vegeta plot`) :

![Latences vegeta](captures/42-vegeta-latences.png)

Netdata sur l'instance pendant l'attaque : CPU ≈ 34 %, ~61 Mbit/s envoyés :

![Netdata sous vegeta](captures/41-vegeta-netdata-sous-charge.png)

CloudWatch, côté load balancer : ~90 000 requêtes par minute, toutes en 2xx, aucune erreur 5xx :

![CloudWatch requêtes](captures/43-vegeta-cloudwatch-requetes.png)

CPU moyen du groupe et nombre d'instances : le CPU dépasse 20 %, l'ASG passe à 2 instances,
puis revient à 1 après l'attaque :

![CloudWatch CPU et instances](captures/44-vegeta-cloudwatch-cpu-instances.png)

Temps de réponse des instances vu par l'ALB :

![CloudWatch latence](captures/45-vegeta-cloudwatch-latence.png)

Fichiers bruts : [`10-vegeta-rapport.json`](logs/10-vegeta-rapport.json) (rapport final) et
[`10-vegeta-report-every-1s.txt`](logs/10-vegeta-report-every-1s.txt) (rapport cumulé, seconde par seconde).

## 11. Enregistrement de l'ALB dans Backstage

Le load balancer est décrit dans [`catalog-info.yaml`](../catalog-info.yaml) (entité `Resource`
de type `load-balancer`, propriétaire `demo-team`, même convention que les autres ressources
du catalogue). Le dépôt est publié en miroir sur
[GitHub](https://github.com/BobLeClou/insset_tp_garat_aws), seule source que ce Backstage
sait lire. Le fichier a été enregistré via *Register Existing Component* :

```
https://github.com/BobLeClou/insset_tp_garat_aws/blob/main/catalog-info.yaml
```

Résultat : l'entité **`resource:default/garat-alb`** (« ALB public Resto (GARAT) »), avec sa
description, ses tags et des liens vers le site, Netdata et le code source :
<https://backstage.sandbox.ggops.com/catalog/default/resource/garat-alb>

![Backstage](captures/50-backstage-garat-alb.jpg)

---

## Contenu du dossier

| Fichier | Contenu |
|---------|---------|
| `captures/01-…09-*.png` | Sorties de commandes AWS CLI, rendues en image |
| `captures/10-…12-*.png` | Captures du site et de Netdata (navigateur Chrome) |
| `captures/20-…21-*.png` | Captures Netdata pendant le test de charge |
| `captures/30-…32-*.png` | Graphes générés par CloudWatch |
| `captures/10-vegeta-*.png`, `40-…45-*.png` | Partie 5 : test vegeta (log, Netdata, latences, CloudWatch) |
| `logs/*.txt` | Sorties texte brutes, horodatées, des mêmes commandes |

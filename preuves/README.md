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

---

## Contenu du dossier

| Fichier | Contenu |
|---------|---------|
| `captures/01-…09-*.png` | Sorties de commandes AWS CLI, rendues en image |
| `captures/10-…12-*.png` | Captures du site et de Netdata (navigateur Chrome) |
| `captures/20-…21-*.png` | Captures Netdata pendant le test de charge |
| `captures/30-…32-*.png` | Graphes générés par CloudWatch |
| `logs/*.txt` | Sorties texte brutes, horodatées, des mêmes commandes |

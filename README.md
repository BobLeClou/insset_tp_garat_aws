# TP INSSET – Autoscaling AWS avec Terraform

Site **Restaurant** servi par un groupe d'instances EC2 qui s'agrandit ou se réduit
selon la charge CPU, derrière un **Application Load Balancer**, avec **Netdata**
pour le monitoring.

| URL                       | Contenu                                      |
|---------------------------|----------------------------------------------|
| `http://<DNS_ALB>/`       | Site Restaurant (nginx :8080 sur les instances) |
| `http://<DNS_ALB>:8080/v1/` | Dashboard Netdata (:19999 sur les instances) |
| `http://<DNS_ALB>/whoami.txt` | Instance qui a répondu (répartition de charge) |

## Architecture

```
                      Internet
                         │
          :80 (site)     │     :8080 (Netdata)
                ┌────────▼────────┐
  subnets       │  ALB resto-alb  │      SG resto-alb : 80, 8080 depuis Internet
  publics       └───┬─────────┬───┘
                    │         │
       TG resto-http│:8080    │:19999 TG resto-netdata
                    │         │
  subnets       ┌───▼─────────▼───┐
  privés        │ ASG resto-asg   │      SG resto : 8080, 19999 depuis l'ALB
                │ 1 à 2 instances │                 22 depuis le bastion
                │ AMI resto-v2    │
                └────────┬────────┘
                         │  CPUUtilization (moyenne du groupe)
                ┌────────▼────────┐
                │   CloudWatch    │  >= 20 % pendant 2 min → +1 instance
                │                 │  <  20 % pendant 2 min → -1 instance
                └─────────────────┘
```

Le dépôt est découpé en 3 étapes, à appliquer **dans l'ordre** :

| Dossier          | Rôle |
|------------------|------|
| `1-vpc/`         | Réseau : VPC `insset-vpc`, 3 subnets publics + 3 privés, internet gateway, NAT gateway, tables de routage, **bastion SSH** |
| `2-ami/`         | Images machine : `resto-v1` (nginx + site) puis `resto-v2` (v1 + Netdata + stress) |
| `3-autoscaling/` | Squelette du prof complété : ALB, Auto Scaling Group, policies de scaling et alarmes CloudWatch |
| `4-load-test/`   | Partie 5 : injecteur de charge c5.large avec [vegeta](https://github.com/tsenart/vegeta) |
| `catalog-info.yaml` | Description de l'ALB pour le catalogue Backstage |

Chaque étape retrouve les ressources de la précédente par leur **nom** grâce au
module [terraform-aws-discovery](https://github.com/Lowess/terraform-aws-discovery)
(d'où l'importance des conventions de nommage `<vpc_name>-public-<az>`, etc.).

### C'est quoi une AMI ?

Une **AMI** (*Amazon Machine Image*) est une photo du disque d'une machine déjà
configurée. Au lieu d'installer nginx, le site et Netdata à chaque démarrage, on
le fait **une seule fois** sur une machine temporaire, on la « photographie », et
l'autoscaling lance toutes ses instances à partir de cette photo : elles sont
prêtes en quelques secondes, sans dépendre d'Internet.

## Prérequis

* Terraform >= 1.3 et AWS CLI v2
* Un profil AWS CLI avec les identifiants du Learner Lab AWS Academy
  (ici `tp_insset`, à recopier depuis *AWS Details* à chaque nouvelle session)
* La clé privée de la paire `vockey` : `labsuser.pem`, placée à côté du dépôt
  (`../labsuser.pem`), **jamais dans le dépôt**

Les identifiants ne sont écrits nulle part dans le code : Terraform les lit dans
le profil désigné par `AWS_PROFILE`.

```powershell
$env:AWS_PROFILE = "tp_insset"
aws sts get-caller-identity
```

## Déploiement

```powershell
cd 1-vpc;         terraform init; terraform apply; cd ..
cd 2-ami;         terraform init; terraform apply; cd ..   # ~15 min
cd 3-autoscaling; terraform init; terraform apply; cd ..
```

`2-ami` lance une instance temporaire, y exécute
[`install-website.sh`](2-ami/scripts/install-website.sh) en SSH, crée l'AMI `resto-v1`,
puis recommence à partir de la v1 avec
[`install-netdata.sh`](2-ami/scripts/install-netdata.sh) pour créer `resto-v2`.
Les instances temporaires sont ensuite arrêtées.

Les URL s'affichent à la fin de l'apply de `3-autoscaling` :

```powershell
terraform -chdir=3-autoscaling output
```

> Le load balancer met 1 à 2 minutes à considérer les instances comme saines
> (*healthy*) : en attendant, il répond `502` / `503`.

## Tester l'autoscaling

1. Récupérer l'IP du bastion et l'IP privée d'une instance :

   ```powershell
   terraform -chdir=1-vpc output bastion_public_ip
   aws ec2 describe-instances --filters "Name=tag:Name,Values=resto" "Name=instance-state-name,Values=running" --query "Reservations[].Instances[].PrivateIpAddress" --output text
   ```

2. Se connecter à l'instance en rebondissant par le bastion.

   Sous Windows, OpenSSH refuse une clé lisible par d'autres utilisateurs
   (`UNPROTECTED PRIVATE KEY FILE`). À faire une fois :

   ```powershell
   icacls ..\labsuser.pem /inheritance:r /grant:r "$($env:USERNAME):(R)"
   icacls ..\labsuser.pem /remove "*S-1-5-11" "*S-1-5-32-545"
   ```

   Puis :

   ```powershell
   ssh -i ..\labsuser.pem -o ProxyCommand="ssh -i ..\labsuser.pem -W %h:%p ubuntu@<IP_BASTION>" ubuntu@<IP_PRIVEE>
   ```

3. Charger le CPU pendant 10 minutes :

   ```bash
   stress --cpu 1 --timeout 600
   ```

4. Observer :
   * Netdata (`http://<DNS_ALB>:8080/v1/`) : le CPU monte à 100 %
   * CloudWatch → *Alarms* : `resto-cpu-high` passe en **ALARM** après ~2 min
   * EC2 → *Auto Scaling Groups* → `resto-asg` → *Activity* : une 2ᵉ instance est lancée
   * `http://<DNS_ALB>/whoami.txt` : les réponses alternent entre les 2 instances

5. Arrêter `stress` (ou attendre la fin) : `resto-cpu-low` passe en ALARM et
   l'ASG redescend à 1 instance.

Bonus : terminer une instance à la main dans la console → l'ASG la recrée
automatiquement pour respecter `min_size = 1`.

## Preuves

Le dossier [`preuves/`](preuves/README.md) contient les captures et les logs horodatés de tous les
tests (site, Netdata, auto-réparation, scale-out / scale-in, graphes CloudWatch).

## Paramètres principaux (`3-autoscaling/variables.tf`)

| Variable                  | Défaut     | Rôle |
|---------------------------|------------|------|
| `ami_name`                | `resto-v2` | AMI lancée par l'ASG |
| `asg_min_size` / `asg_max_size` | `1` / `2` | Limites imposées par AWS Academy |
| `cpu_scale_out_threshold` | `20`       | CPU (%) à partir duquel on ajoute une instance |
| `cpu_scale_in_threshold`  | `20`       | CPU (%) en dessous duquel on en retire une |
| `alarm_evaluation_periods`| `2`        | Nombre de minutes consécutives avant déclenchement |
| `scaling_cooldown`        | `120`      | Pause (s) entre deux actions de scaling |
| `alb_netdata_port`        | `8080`     | Port public de Netdata sur le load balancer |

## Nettoyage

Le Learner Lab a un budget limité : la NAT gateway et le load balancer sont
facturés à l'heure. Tout détruire dans l'ordre **inverse** :

```powershell
cd 3-autoscaling; terraform destroy; cd ..
cd 2-ami;         terraform destroy; cd ..
cd 1-vpc;         terraform destroy; cd ..
```

## Consignes et sources

* [`1-vpc/README.md`](1-vpc/README.md) : consignes du TP VPC
* [`3-autoscaling/README.md`](3-autoscaling/README.md) : consignes du TP autoscaling
* Site : [Lowess/restaurant-landingpage](https://github.com/Lowess/restaurant-landingpage) (release `v1.0.0`)

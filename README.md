# Sentry self-hosted — déploiement Ansible

Playbook Ansible idempotent qui déploie / met à jour **Sentry self-hosted**
sur des VMs Debian. S'appuie sur le dépôt officiel
[`getsentry/self-hosted`](https://github.com/getsentry/self-hosted) (clone à un
tag versionné, configs templatisées, `install.sh` rejoué à chaque changement).

## Structure

    ansible.cfg                 # défauts Ansible (inventory.yml par défaut)
    inventory.yml               # inventaire Vagrant (dev local)
    inventory-prod.yml.example  # modèle d'inventaire prod
    Vagrantfile                 # VM Debian 12 de test (16 Go RAM / 4 vCPU)
    playbook.yml                # entrée
    requirements.yml            # collections Ansible requises
    .ansible-lint / .yamllint   # config lint (cf. make lint)
    .github/workflows/ci.yml    # CI : yamllint + ansible-lint + syntax-check
    group_vars/
      all.yml                   # variables communes (version, URL, SMTP, ...)
      prod.yml                  # surcharges prod (HTTPS, retention, SMTP on)
      vault.yml.example         # template des secrets — à copier en vault.yml
    roles/
      docker/                   # Docker CE + plugin Compose v2
      sentry/                   # clone, config, install.sh, systemd, healthcheck
      backup/                   # script + cron quotidien

## Prérequis (poste de contrôle)

- Ansible ≥ 2.16 (`ansible-core`)
- Collections `community.general` et `ansible.posix` :

      ansible-galaxy collection install -r requirements.yml
      # ou :  make deps

- Pour le lint local : `ansible-lint` et `yamllint` (`pip install ansible-lint yamllint`)
- Pour Vagrant : VirtualBox ou libvirt

## Premier déploiement

1. Préparer la VM :

       vagrant up

2. Préparer les secrets :

       cp group_vars/vault.yml.example group_vars/vault.yml
       # éditer: sentry_secret_key (`openssl rand -hex 32`),
       #        sentry_postgres_password, sentry_superuser_password
       ansible-vault encrypt group_vars/vault.yml

3. Vérifier la connectivité :

       ansible -i inventory.yml sentry -m ping --ask-vault-pass

4. Lancer le déploiement :

       ansible-playbook playbook.yml --ask-vault-pass

Premier run ≈ 15-25 min (pull des images, migrations DB, bootstrap ClickHouse).
Au terme, l'UI répond sur `http://localhost:9000` (port forwarding Vagrant).

## Mise à jour

1. Éditer `group_vars/all.yml` :

       sentry_version: "26.4.2"   # nouveau tag de release

2. Rejouer **le même playbook** :

       ansible-playbook playbook.yml --ask-vault-pass

   Le rôle détecte le changement de tag, fait un `git checkout`, ré-applique
   les configs, relance `install.sh` (= migrations & rebuild), puis redémarre
   le service systemd.

## Passage en production

Un inventaire prod modèle est fourni — copier puis adapter :

    cp inventory-prod.yml.example inventory-prod.yml
    # éditer hostname, ansible_user, IP privée
    make install INVENTORY=inventory-prod.yml

Les variables d'environnement (URL HTTPS, retention, SMTP, etc.) vivent dans
`group_vars/prod.yml` (chargé automatiquement parce que les hosts sont dans
le groupe `prod`). Les secrets restent dans `group_vars/vault.yml` (chiffré).

En `sentry_env: prod`, le playbook refuse de partir si :

- `vault.yml` n'est pas chiffré ansible-vault,
- `sentry_url_prefix` n'est pas en HTTPS ou contient `example.*`,
- `sentry_bind_address` vaut `0.0.0.0`,
- l'email du superuser pointe sur un domaine `example.*`,
- les secrets sont restés à leur valeur d'exemple (`CHANGE_ME_*`) ou trop courts,
- SMTP est activé mais `sentry_smtp_password` est vide.

Le reverse proxy (nginx, Traefik, etc.) est géré hors playbook : il proxy
vers `sentry_bind_address:9000` et fait la terminaison TLS. Mettre
`X-Forwarded-Proto: https` pour que Sentry génère des URLs en https.

### Healthcheck

Le rôle installe un timer systemd qui curl `/_health/` toutes les 5 min
(`sentry_healthcheck_interval`). État courant :

    systemctl status sentry-healthcheck.timer
    systemctl is-failed sentry-healthcheck.service
    tail -F /var/log/sentry-healthcheck.log

Un monitoring externe (Datadog systemd, node_exporter textfile, etc.) peut
remonter une alerte sur `is-failed` ou parser le log.

## Idempotence — comment ça fonctionne

| Élément | Détection de changement |
|---|---|
| Version Sentry | marqueur `/var/lib/sentry-deploy/installed_version` + tag git |
| Configs (`config.yml`, `sentry.conf.py`, `.env.custom`) | hash de template Ansible |
| Unit systemd | hash de template Ansible |
| Superuser | marqueur `/var/lib/sentry-deploy/superuser_created` |

Tout changement (version, conf, unit) déclenche le handler `sentry_changed` :

1. `install.sh` est rejoué (idempotent côté Sentry → upgrade en place)
2. Le marqueur de version est écrit
3. `systemctl restart sentry` relance la stack

Sans changement, l'exécution est entièrement no-op après quelques secondes.

## Sauvegardes

Cron quotidien (par défaut 03h30) → `/var/backups/sentry/<UTC-timestamp>/` :

- `postgres.dump.gz` — `pg_dump -Fc` gzip
- `clickhouse.tar.gz` — `BACKUP DATABASE` puis tar
- `sentry-data.tar.gz` — volume des uploads (avatars, etc.)
- `MANIFEST` — version + tailles

Rétention : `sentry_backup_retention_days` jours (14 par défaut).
Log : `/var/log/sentry-backup.log` (rotation hebdo, 8 archives).

## Opérations courantes

    # Statut
    systemctl status sentry
    cd /opt/sentry && docker compose ps

    # Logs
    cd /opt/sentry && docker compose logs -f web

    # Restauration Postgres
    gunzip -c /var/backups/sentry/<TS>/postgres.dump.gz \
      | docker compose -f /opt/sentry/docker-compose.yml exec -T postgres \
        pg_restore -U postgres -d postgres --clean --if-exists

    # Réinitialiser le marqueur de superuser (pour recréer un compte)
    rm /var/lib/sentry-deploy/superuser_created

## CI / lint

Le repo embarque `.yamllint`, `.ansible-lint` et un workflow GitHub Actions
(`.github/workflows/ci.yml`) qui exécute, sur chaque PR :

- `yamllint .`
- `ansible-lint`
- `ansible-playbook playbook.yml --syntax-check`

Reproductible en local :

    make deps   # ansible-galaxy collection install -r requirements.yml
    make lint

## Limites connues

- Pas de support multi-host : la stack tourne entièrement sur une seule VM
  (architecture officielle de Sentry self-hosted).
- Pas de HA / réplication Postgres dans ce playbook — utiliser les backups.
- L'installation initiale demande au minimum 16 Go de RAM et 4 vCPU.

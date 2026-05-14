# Makefile — opérations courantes sur le déploiement Sentry.
#
# Cibles principales :
#   make install [VERSION=24.11.1]          → installe / met à jour Sentry
#   make backup                              → déclenche un backup immédiat
#   make list-backups                        → liste les backups existants
#   make restore BACKUP=/path CONFIRM=yes    → restaure une sauvegarde donnée
#
# Voir `make help` pour la liste complète.

# -----------------------------------------------------------------------------
# Variables (surchargeables sur la ligne de commande)
# -----------------------------------------------------------------------------

INVENTORY     ?= inventory.yml
VERSION       ?=
BACKUP        ?=
CONFIRM       ?=
ANSIBLE_OPTS  ?=

# Détecte automatiquement si group_vars/vault.yml est chiffré et ajoute le flag.
# Surcharge possible : VAULT_OPTS="--vault-password-file ~/.vault_pass"
ifeq ($(shell test -f group_vars/vault.yml && head -c 16 group_vars/vault.yml 2>/dev/null | grep -q ANSIBLE_VAULT && echo yes),yes)
VAULT_OPTS    ?= --ask-vault-pass
else
VAULT_OPTS    ?=
endif

VERSION_OPT   := $(if $(VERSION),-e sentry_version=$(VERSION),)

ANSIBLE       := ansible -i $(INVENTORY) sentry $(VAULT_OPTS) $(ANSIBLE_OPTS)
PLAYBOOK      := ansible-playbook -i $(INVENTORY) playbook.yml $(VAULT_OPTS) $(ANSIBLE_OPTS)

# -----------------------------------------------------------------------------
# Cibles
# -----------------------------------------------------------------------------

.DEFAULT_GOAL := help
.PHONY: help install upgrade backup list-backups restore ping syntax check vm-up vm-destroy install-log stack-log stack-ps upgrade-path lint deps

help:  ## Liste les cibles disponibles
	@awk 'BEGIN {FS = ":.*##"; printf "Usage:\n  make \033[36m<target>\033[0m [VARIABLES]\n\nCibles:\n"} \
	  /^[a-zA-Z_-]+:.*##/ {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@printf "\nVariables courantes:\n"
	@printf "  \033[36m%-16s\033[0m %s\n" \
	  "VERSION"       "Tag Sentry à installer (ex: 26.4.2). Si omis, valeur de group_vars/all.yml." \
	  "BACKUP"        "Chemin d'un dossier de backup sur l'hôte (pour 'restore')." \
	  "CONFIRM"       "Doit valoir 'yes' pour exécuter 'restore' (garde-fou)." \
	  "INVENTORY"     "Fichier d'inventaire (défaut: inventory.yml)." \
	  "ANSIBLE_OPTS"  "Flags Ansible additionnels (ex: --diff --check, -l prod)."

install:  ## Installe / met à jour Sentry. Override version: make install VERSION=26.4.2
	$(PLAYBOOK) $(VERSION_OPT)

upgrade: install  ## Alias de 'install' — bumper VERSION puis make upgrade VERSION=...

upgrade-path:  ## Upgrade en cascade via les hard stops officiels. FROM=<ver> TO=<ver> CONFIRM=yes [BACKUP=no pour skip les backups intermédiaires]
	@if [ -z "$(FROM)" ] || [ -z "$(TO)" ]; then \
	  echo "Usage: make upgrade-path FROM=24.1.1 TO=26.4.2 CONFIRM=yes [BACKUP=no]" >&2 ; \
	  echo "  Hard stops connus: 24.8.0, 25.5.1" >&2 ; \
	  echo "  BACKUP=yes (défaut) : prend un snapshot avant chaque hop." >&2 ; \
	  exit 2 ; fi
	@case "$$(printf '%s' '$(CONFIRM)' | tr A-Z a-z)" in yes|y) ;; *) \
	  echo "Refus: 'upgrade-path' enchaîne plusieurs installs (~10-20 min chacune)." >&2 ; \
	  echo "Relancer avec CONFIRM=yes pour procéder." >&2 ; \
	  exit 2 ;; esac
	@set -e ; \
	  FROM='$(FROM)' ; TO='$(TO)' ; BACKUP_BETWEEN='$(BACKUP)' ; \
	  if [ "$$FROM" = "$$TO" ]; then \
	    echo "FROM == TO ($$FROM) — rien à faire." ; exit 0 ; fi ; \
	  if [ "$$(printf '%s\n%s\n' "$$FROM" "$$TO" | sort -V | tail -1)" != "$$TO" ]; then \
	    echo "ERREUR: TO ($$TO) doit être >= FROM ($$FROM). Downgrade non supporté." >&2 ; \
	    exit 2 ; fi ; \
	  HARD_STOPS="24.8.0 25.5.1" ; \
	  AVOID="24.12.0 25.6.0 25.6.1 25.9.0 25.12.0 26.2.0 26.3.0 26.4.0 26.4.1" ; \
	  for v in $$AVOID ; do \
	    if [ "$$v" = "$$TO" ] || [ "$$v" = "$$FROM" ]; then \
	      echo "ATTENTION: $$v est documentée comme cassée par Sentry. Cible suivante recommandée." >&2 ; \
	    fi ; \
	  done ; \
	  needed="" ; \
	  for hop in $$HARD_STOPS ; do \
	    if [ "$$(printf '%s\n%s\n' "$$FROM" "$$hop" | sort -V | tail -1)" = "$$hop" ] && \
	       [ "$$(printf '%s\n%s\n' "$$hop" "$$TO" | sort -V | tail -1)" = "$$TO" ] && \
	       [ "$$hop" != "$$FROM" ] && [ "$$hop" != "$$TO" ]; then \
	      needed="$$needed $$hop" ; \
	    fi ; \
	  done ; \
	  echo "================================================================" ; \
	  echo " Upgrade Path Plan" ; \
	  echo "================================================================" ; \
	  echo " From:   $$FROM" ; \
	  echo " To:     $$TO" ; \
	  if [ -n "$$needed" ]; then \
	    echo " Hops:  $$needed (hard stops obligatoires)" ; \
	  else \
	    echo " Hops:  (aucun hard stop dans cette plage)" ; \
	  fi ; \
	  if [ "$${BACKUP_BETWEEN:-yes}" != "no" ]; then \
	    echo " Backup before each hop: yes" ; \
	  else \
	    echo " Backup before each hop: NO (BACKUP=no)" ; \
	  fi ; \
	  echo "================================================================" ; \
	  echo "" ; \
	  for v in $$needed $$TO ; do \
	    echo "" ; \
	    echo ">>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>" ; \
	    if [ "$${BACKUP_BETWEEN:-yes}" != "no" ]; then \
	      echo ">>> Snapshot avant upgrade vers $$v" ; \
	      $(MAKE) backup ; \
	    fi ; \
	    echo ">>> make install VERSION=$$v" ; \
	    $(MAKE) install VERSION=$$v ; \
	  done ; \
	  echo "" ; \
	  echo "================================================================" ; \
	  echo " Upgrade $$FROM -> $$TO terminée." ; \
	  echo "================================================================"

backup:  ## Lance un backup immédiat sur l'hôte Sentry
	$(ANSIBLE) -b -m command -a '/usr/local/sbin/sentry-backup.sh'

list-backups:  ## Liste les backups existants sur l'hôte
	$(ANSIBLE) -b -m command -a 'ls -lh /var/backups/sentry/'

restore:  ## Restaure une sauvegarde. Requis: BACKUP=<dir> CONFIRM=yes
	@if [ -z "$(BACKUP)" ]; then \
	  echo "Usage: make restore BACKUP=/var/backups/sentry/<TIMESTAMP> CONFIRM=yes" >&2; \
	  exit 2; \
	fi
	@case "$$(printf '%s' '$(CONFIRM)' | tr A-Z a-z)" in yes|y) ;; *) \
	  echo "Refus: 'restore' écrase l'état Sentry actuel." >&2; \
	  echo "Relancer avec CONFIRM=yes pour procéder (ex:" >&2; \
	  echo "  make restore BACKUP=$(BACKUP) CONFIRM=yes)" >&2; \
	  exit 2 ;; esac
	$(ANSIBLE) -b -m command -a '/usr/local/sbin/sentry-restore.sh $(BACKUP) --yes'

ping:  ## Vérifie la connectivité SSH avec l'inventaire
	$(ANSIBLE) -m ping

syntax:  ## ansible-playbook --syntax-check (no vault needed)
	ansible-playbook -i $(INVENTORY) playbook.yml --syntax-check \
	  -e sentry_secret_key=$$(printf '%032d' 0) \
	  -e sentry_superuser_password=xxxxxxxxxxxx \
	  -e sentry_smtp_password=x

deps:  ## Installe les collections Ansible requises (requirements.yml)
	ansible-galaxy collection install -r requirements.yml

lint:  ## yamllint + ansible-lint + syntax-check (identique au CI)
	yamllint .
	ansible-lint
	$(MAKE) syntax

check:  ## Dry-run: lance le playbook en mode --check --diff
	$(PLAYBOOK) $(VERSION_OPT) --check --diff

vm-up:  ## Démarre (ou recrée) la VM Vagrant locale
	vagrant up

install-log:  ## Tail en temps réel le log install.sh sur la VM (Ctrl-C pour quitter, Vagrant uniquement)
	-@vagrant ssh -c 'sudo tail -F $$(ls -t /opt/sentry/sentry_install_log-*.txt 2>/dev/null | head -1)' 2>/dev/null

stack-log:  ## Tail les logs docker compose du stack Sentry (Ctrl-C pour quitter, Vagrant uniquement)
	-@vagrant ssh -c 'cd /opt/sentry && sudo docker compose --env-file .env.custom logs -f --tail=50' 2>/dev/null

stack-ps:  ## Liste les containers Sentry et leur état de santé
	-@vagrant ssh -c 'cd /opt/sentry && sudo docker compose --env-file .env.custom ps' 2>/dev/null

vm-destroy:  ## Détruit la VM Vagrant locale. Requis: CONFIRM=yes
	@case "$$(printf '%s' '$(CONFIRM)' | tr A-Z a-z)" in yes|y) ;; *) \
	  echo "Refus: 'vm-destroy' supprime la VM Vagrant et tous ses volumes/données." >&2; \
	  echo "Relancer avec CONFIRM=yes pour procéder:" >&2; \
	  echo "  make vm-destroy CONFIRM=yes" >&2; \
	  exit 2 ;; esac
	vagrant destroy -f

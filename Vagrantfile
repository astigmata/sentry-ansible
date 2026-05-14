# -*- mode: ruby -*-
# vi: set ft=ruby :
#
# Cible: Debian 12 (bookworm), identique à la production.
# La VM ne fait que préparer le réseau, l'OS et l'accès SSH.
# Tout le reste (Docker, Sentry, systemd, cron de backup) est fait par le
# playbook Ansible afin de garder un chemin de déploiement unique entre
# Vagrant et les VMs réelles.

Vagrant.configure("2") do |config|
  config.vm.box = "debian/bookworm64"
  config.vm.hostname = "sentry"

  # Pas de dossier partagé : Ansible passe par SSH, on n'a donc pas besoin
  # des Guest Additions (ce qui évite la recompilation au boot et le bug
  # "linux-headers-$(uname -r) introuvable" sur certaines box).
  config.vm.synced_folder ".", "/vagrant", disabled: true

  # Si le plugin vagrant-vbguest est installé, on coupe l'auto-update.
  if Vagrant.has_plugin?("vagrant-vbguest")
    config.vbguest.auto_update = false
    config.vbguest.no_install  = true
  end

  # Web UI Sentry (nginx interne de la stack self-hosted écoute sur 9000)
  config.vm.network "forwarded_port", guest: 9000, host: 9000

  # Sentry self-hosted 26.x avec COMPOSE_PROFILES=feature-complete tourne
  # ~60 containers — 16 Go ne suffisent pas (OOM / swap thrash). 32 Go OK.
  config.vm.provider "virtualbox" do |vb|
    vb.name   = "sentry"
    vb.memory = 32768
    vb.cpus   = 4
  end

  config.vm.provider "libvirt" do |lv|
    lv.memory = 32768
    lv.cpus   = 4
  end

  config.ssh.insert_key = false
end

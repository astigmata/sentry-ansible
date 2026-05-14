#!/bin/bash
cd /vagrant
/opt/ansible-venv/bin/ansible-playbook deploy_sentry.yml -i inventory -e env=prod

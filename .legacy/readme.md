```

## Usage Instructions

**1. Save the playbook** as `sentry-deployment.yml`

**2. Create an inventory file** (`inventory.ini`):
```ini
[sentry]
your-server-ip ansible_user=vagrant ansible_ssh_private_key_file=.vagrant/machines/default/virtualbox/private_key
```

**3. Create a variables file** for sensitive data (`vars.yml`):
```yaml
vault_sentry_admin_password: "YourSecurePassword123!"
vault_sentry_secret_key: ""  # Leave empty for auto-generation
sentry_event_retention_days: 90
sentry_admin_email: "admin@yourcompany.com"
```

**4. Run the playbook**:
```bash
ansible-playbook -i inventory.ini sentry-deployment.yml -e @vars.yml
```

## Key Features

**✅ Production-Ready**: Complete installation with proper resource configuration
**✅ Single-Run Success**: Handles all dependencies, volumes, and configurations  
**✅ Vagrant Compatible**: Optimized for development and testing environments
**✅ Auto-Recovery**: Systemd service ensures automatic restart after reboot
**✅ Backup System**: Automated weekly backups of all persistent data
**✅ Health Monitoring**: Built-in health checks and validation
**✅ Security Focused**: Proper file permissions and secret management
**✅ Resource Optimized**: System tuning for Docker and Sentry workloads

This playbook provides a complete, production-ready Sentry self-hosted deployment that works flawlessly on the first run while maintaining all the flexibility and robustness needed for ongoing operations.
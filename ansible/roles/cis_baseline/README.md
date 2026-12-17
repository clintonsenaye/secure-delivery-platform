# cis_baseline

Makes Ubuntu servers (22.04 or newer) safer, following **CIS**, a widely used security
checklist. It is an Ansible **role**: a reusable set of server settings.

Use it for ordinary servers. Do not use it on Kubernetes nodes, which are replaced when
they go wrong, not repaired.

## What it does

| Area | Result | Turn off with |
|---|---|---|
| Remote login (SSH) | Keys only, and no direct administrator login | `cis_manage_ssh: false` |
| Firewall | Incoming traffic is blocked unless allowed | `cis_manage_firewall: false` |
| Activity log (auditd) | Records important changes | `cis_manage_auditd: false` |
| Updates | Security fixes install automatically | `cis_manage_updates: false` |
| Passwords | Strong passwords, and a pause after failed attempts | `cis_manage_password_policy: false` |

## How to run it

You need Ansible 2.15 or newer.

```bash
cd ansible
ansible-galaxy collection install -r requirements.yml
cp inventory/hosts.example.ini inventory/hosts.ini   # edit: list your servers
ansible-playbook site.yml --check --diff             # preview
ansible-playbook site.yml                            # apply
```

## How it avoids locking you out

```mermaid
flowchart LR
    A["Test the new<br/>login settings"] --> B["Allow remote login<br/>in the firewall"] --> C["Block everything<br/>else"] --> D["Confirm remote login<br/>is still allowed"]
```

## Where we are less strict than CIS

| Setting | Our choice | Why |
|---|---|---|
| Activity log is full | Replace the oldest entries | Shutting down would cause an outage |
| Lock the logging rules | Off | Each later change would need a restart |
| Restart after updates | Off | A surprise restart can cause an outage |

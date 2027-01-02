# Installation Guide

## Prerequisites

- **Operating System**: macOS, Linux, or Windows with WSL2
- **Hardware**: 16GB RAM minimum (32GB recommended), 50GB free disk space
- **Software**: [Rancher Desktop](https://rancherdesktop.io/) installed with Kubernetes enabled

## Step 1: Install Rancher Desktop

Rancher Desktop provides Kubernetes and Docker for your local environment.

1. Download from [rancherdesktop.io](https://rancherdesktop.io/)
2. Install and launch
3. Enable Kubernetes: open **Preferences** > **Kubernetes** and check **Enable Kubernetes**. Click **Apply**.
4. Wait until the status bar at the bottom shows **Kubernetes:1.34.4** (or similar version) — this means Kubernetes is ready.
5. Allocate at least **8GB RAM** and **4 CPU cores** in **Preferences** > **Virtual Machine**

![Enable Kubernetes in Rancher Desktop Preferences](/img/enable-kubernetes.png)

:::note
If you have Docker Desktop installed, uninstall it first as it conflicts with Rancher Desktop.
:::

Verify it's ready:

```bash
kubectl get nodes
docker version
```

You should see one node in `Ready` state.

## Step 2: Download the UIS CLI

The `uis` script is the only file you need. The container image with all tools is pulled automatically on first run.

**macOS / Linux:**

```bash
curl -fsSL https://raw.githubusercontent.com/helpers-no/urbalurba-infrastructure/main/uis -o uis
chmod +x uis
```

**Windows (PowerShell):**

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/helpers-no/urbalurba-infrastructure/main/uis.ps1" -OutFile "uis.ps1"
```

## Step 3: Start UIS

```bash
./uis start
```

On first run this will:
1. Pull the `uis-provision-host` container image from the registry
2. Create `.uis.extend/` and `.uis.secrets/` configuration directories
3. Initialize default secrets and config files
4. Start the provision host container

## Your admin password

A new install makes a random admin password of its own. One password opens the admin pages of the services you deploy (ArgoCD, Grafana, Authentik, pgAdmin and the others).

```bash
./uis secrets show
```

It prints the password and the user names that go with it. To choose your own, edit `DEFAULT_ADMIN_PASSWORD` in `.uis.secrets/secrets-config/00-common-values.env.template` (not with `!`, `$`, `` ` ``, `\` or `"`), then run `./uis secrets generate && ./uis secrets apply` and deploy the services you use again. Some services only take a password when they are first installed, so choose early.

**Installs made before 1.6.319 keep the password they have.** If yours still has one of the public ones (`LocalDev@123` or `TestPassword@123`), change it this way before anybody else can reach the server.

If you remove `.uis.secrets/` but keep the cluster, the next start makes a new password that services already installed do not know. Keep the folder, or remove both.

Database passwords between services are still the development defaults, which are public. Set your own before a server is shared.

## Verify Installation

```bash
# Check the container is running
./uis container

# List all available services
./uis list
```

All services should show "Not deployed".

## What You Get

After installation, your directory contains:

```
my-project/
├── uis                   # UIS CLI (the only file you downloaded)
├── .uis.extend/          # Service configuration (yours to edit)
├── .uis.secrets/         # Passwords, API keys, certificates (gitignored)
└── .gitignore            # Auto-created, excludes .uis.secrets/
```

Everything else — Ansible playbooks, Helm charts, Kubernetes manifests, and CLI tools — lives inside the container image.

## Updating UIS

To update the container image to the latest version:

```bash
./uis pull
```

This pulls the latest image and restarts the container.

If you need new CLI commands that were added after your initial install, update the wrapper script first by re-running the download from Step 2:

**macOS / Linux:**

```bash
curl -fsSL https://raw.githubusercontent.com/helpers-no/urbalurba-infrastructure/main/uis -o uis
chmod +x uis
```

**Windows (PowerShell):**

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/helpers-no/urbalurba-infrastructure/main/uis.ps1" -OutFile "uis.ps1"
```

Then run `./uis pull` to update the container.

If `./uis pull` says it went **backwards**, keep the line it writes to `uis-older-image.log` and report it. To get a particular version: `UIS_IMAGE=ghcr.io/helpers-no/uis-provision-host:<version> ./uis pull`.

## Next Steps

- **[Getting Started](./overview.md)** — Deploy your first service
- **[Services Overview](./services.md)** — See all available services
- **[Architecture](./architecture.md)** — Understand how UIS works

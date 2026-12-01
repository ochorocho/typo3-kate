# Getting started

The cluster comes from a separate repository, [kate-infrastructure](https://git.ochorocho.dev/ochorocho/kate-infrastructure). Its OpenTofu project creates three Ubuntu 24.04 VMs and turns them into a Kubernetes cluster:

| Node | Role | Default size |
|---|---|---|
| `k8s-master` | k3s server (control plane) | 2 vCPU, 4 GB RAM, 30 GB disk |
| `k8s-worker-1` | k3s agent | 2 vCPU, 4 GB RAM, 30–40 GB disk |
| `k8s-worker-2` | k3s agent | 2 vCPU, 4 GB RAM, 30–40 GB disk |

The master only runs the control plane. Your workloads run on the workers.

## 1. Clone both repositories

Clone them side by side. `./kate` looks for the cluster in `../kate-infrastructure`:

```sh
git clone https://github.com/ochorocho/typo3-kate.git
git clone https://git.ochorocho.dev/ochorocho/kate-infrastructure.git
```

For another location, set `infrastructure:` in `kate-global.yaml` or `KATE_INFRA` (see [Settings](../reference/settings#where-the-files-are)).

## 2. Create the cluster

Follow kate-infrastructure's [README](https://git.ochorocho.dev/ochorocho/kate-infrastructure) and the page for your machine once:

- [macOS host](https://git.ochorocho.dev/ochorocho/kate-infrastructure/-/blob/main/docs/macos.md): Apple Silicon Mac
- [Odroid H2 host](https://git.ochorocho.dev/ochorocho/kate-infrastructure/-/blob/main/docs/odroid.md): x86_64 Linux with KVM
- [Raspberry Pi 5 host](https://git.ochorocho.dev/ochorocho/kate-infrastructure/-/blob/main/docs/raspberry-pi5.md): arm64 Linux with KVM (prepared, untested)

In short:

```sh
cd kate-infrastructure
tofu init
tofu apply -var-file=macos.tfvars -parallelism=1   # or: -var-file=odroid.tfvars
```

`tofu apply` shows a plan. Type `yes` to build. The first run downloads the Ubuntu cloud image (about 600 MB), so it takes about 5–10 minutes. Then it waits until:

1. SSH on the master answers
2. the Kubernetes API is ready
3. all 3 nodes are `Ready`
4. the dashboard has rolled out

It writes `kubeconfig` and `cluster-ca.crt` into the kate-infrastructure checkout. All OpenTofu variables: [Variables](https://git.ochorocho.dev/ochorocho/kate-infrastructure/-/blob/main/docs/variables.md).

::: warning macOS: keep `-parallelism=1`
Homebrew's libvirtd 12.9 crashes when several VMs are created at the same time. See [Troubleshooting](./troubleshooting#libvirtd-crashes-procedure-interrupted).
:::

## Your settings

Settings of typo3-kate live in two places:

- **`kate-global.yaml` in the repository root**: what is yours and cluster-wide (the DNS providers' credentials, the wildcard certificate, Helm values for every site). Git ignores it.
- **`projects/<name>/kate.yaml`**: one per site, no secrets: its domain, the Let's Encrypt environment, the namespace and its own Helm values. See [TYPO3 on the cluster](./typo3#sites-in-projects).

```sh
cp kate-global.example.yaml kate-global.yaml && chmod 600 kate-global.yaml
```

| Section of `kate-global.yaml` | Read by | |
|---|---|---|
| `acme` (`providers`, `defaultProvider`) | `./kate deploy`, `./kate dns` | the DNS providers (Hetzner, Cloudflare, Route 53, DigitalOcean, RFC2136) each site's certificate uses |
| `acme.wildcard` (`domain`, `environment`) | `./kate deploy`, `./kate dns` | one certificate for `*.<domain>`, shared by the sites below it |
| `infrastructure` | `./kate` | path to the kate-infrastructure checkout, default `../kate-infrastructure` |
| `helm` | `./kate deploy` | any value of `k8s/charts/typo3`, for every site, applied after `k8s/values/cluster.yaml` |

Every setting of both files, with defaults and full examples: [Settings](../reference/settings).

Each site sets its domain and Let's Encrypt environment in its own `projects/<name>/kate.yaml`; `kate-global.yaml` has no such settings.

The cluster's own settings are in kate-infrastructure's `settings.yaml` (template `settings.example.yaml`): the Let's Encrypt issuers (`acme:`), extra SSH keys and where the OpenTofu state is kept. With Let's Encrypt, the DNS providers' credentials go into both files.

Without `kate-global.yaml` everything runs on IP addresses with the cluster CA. `k8s/values/cluster.yaml` holds the defaults for this cluster.

## 3. Use it

In kate-infrastructure:

```sh
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes

tofu output dashboard_url                     # http://<master-ip>:30080
$(tofu output -raw dashboard_token_command)   # paste the token into Headlamp
```

More on this in [Dashboard & kubectl](./dashboard). Then come back to typo3-kate and deploy a site: `./kate deploy kate`, see [TYPO3 on the cluster](./typo3#deploy). `./kate` takes the kubeconfig and the registry from the kate-infrastructure checkout.

## 4. Remove it

In kate-infrastructure:

```sh
tofu destroy -var-file=macos.tfvars -parallelism=1 -var allow_data_loss=true
```

This deletes every site's data with the disks. Without `-var allow_data_loss=true`, OpenTofu refuses: see [Data protection](./operations#data-protection).

See [Day-to-day operations](./operations) for rebuilding, resizing and removing only the VMs.

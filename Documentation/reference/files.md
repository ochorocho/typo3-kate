# Files

## Cluster (kate-infrastructure)

The OpenTofu code is a separate repository, [kate-infrastructure](https://git.ochorocho.dev/ochorocho/kate-infrastructure), cloned next to typo3-kate:

```
kate-infrastructure/
├── versions.tf                    OpenTofu and provider versions, provider setup
├── variables.tf                   all settings (see its docs/variables.md)
├── main.tf                        pool, images, network, cloud-init, VMs, readiness
├── dns.tf                         DNS-01 providers for the Let's Encrypt ClusterIssuers
├── kate.tf                        reads settings.yaml
├── outputs.tf                     IPs, SSH commands, dashboard URL, kubeconfig, registry
├── macos.tfvars                   preset: Apple Silicon + socket_vmnet
├── odroid.tfvars                  preset: Odroid H2, NAT or bridge
├── raspberrypi5.tfvars            preset: Raspberry Pi 5, bridge
├── settings.example.yaml          template for settings.yaml (git-ignored): acme, ssh, state
├── templates/
│   ├── user-data.yaml.tftpl       cloud-init: user, packages, /etc/hosts, k3s config + install,
│   │                              registry mirror, NFS export, master manifests
│   ├── registry.yaml.tftpl        image registry on the master (NodePort 30500)
│   ├── storage.yaml.tftpl         csi-driver-nfs + StorageClass nfs
│   ├── gateway.yaml.tftpl         Traefik Gateway API provider, GatewayClass, public-gateway (node IPs)
│   ├── mariadb-operator.yaml.tftpl  mariadb-operator (CRDs + operator)
│   ├── cert-manager.yaml.tftpl    cert-manager + Hetzner DNS webhook
│   ├── acme.yaml.tftpl            Let's Encrypt ClusterIssuers, token Secret
│   ├── network-config.yaml.tftpl  netplan: static IP on lan0, matched by MAC
│   ├── dashboard.yaml.tftpl       Headlamp HelmChart + admin ServiceAccount/token
│   └── domain.xsl.tftpl           libvirt XML patches (aarch64, socket_vmnet)
├── scripts/
│   ├── wait-for-cluster.sh        waits for the nodes, writes kubeconfig
│   ├── push-manifests.sh          copies the platform manifests to the master, waits for them
│   ├── authorized-keys.sh         extra SSH keys from settings.yaml on every node
│   ├── state.sh                   keeps the OpenTofu state in a GitLab project
│   └── dashboard-token.sh         prints the dashboard login token
├── docs/                          host pages (macOS, Odroid, Raspberry Pi 5), variables
└── README.md
```

Generated, and ignored by git:

| File | Contents |
|---|---|
| `.terraform/` | downloaded providers |
| `terraform.tfstate*` | OpenTofu state (unless it is kept in GitLab), **including the k3s token, the CA's private key and the DNS token** |
| `kubeconfig` | admin credentials for the cluster |
| `cluster-ca.crt` | the cluster CA (public). Trust it to avoid browser warnings |
| `.manifests/` | rendered platform manifests, **including the Gateway key and the DNS token** |
| `settings.yaml` | your settings, **including the DNS credentials** |
| `backend.tf` | written by `scripts/state.sh` for the GitLab state |

`.terraform.lock.hcl` pins the exact provider builds. Commit it.

## TYPO3 (repository root)

```
projects/<name>/               one site each
├── kate.yaml                  domain, acme.environment, namespace, nodeIPs, helm: (no secrets)
├── composer.json, composer.lock  the site's packages; path repository ../../packages/*
├── config/sites/              site configuration (versioned, baked into the image)
└── packages/                  the site's own extensions (path repository packages/*, created by ./kate new)
projects/kate/                 the kate site (from bmack/typo3-k8s-starter), namespace typo3
projects/_example/kate.yaml    template for a new site; folders starting with _ are skipped by --all
config/system/                 shared: configuration from environment variables (a site has none of its own)
packages/                      shared: k8s-health (health checks), k8s-starter (site package),
                               imgproxy (ochorocho/kate-imgproxy: EXT:media_processing for imgproxy.enabled)
                               demo-chat (ochorocho/kate-demo-chat: a backend chat through the Mercure hub)
docker/                        production image, built per site (--build-arg PROJECT=<name>, PHP_VERSION, BASE_VARIANT)
                               on base.Dockerfile, the runtime published as ghcr.io/ochorocho/typo3-kate-base:<php>
                               (ImageMagick 7) and :<php>-imgproxy (no image tools);
                               prepare-settings.php runs at build time, prepare-additional.php too
                               (a site's own additional.php: kubernetes.php added at its end)
                               ci.Dockerfile: the CI image ghcr.io/ochorocho/typo3-kate-ci (./kate and its tools,
                               for ./kate deploy --site-dir, see Deploy from GitLab CI)
kate                           the one script (needs gum): deploy, new, status, remove;
                               values and manifests (a site's Helm values, Gateway,
                               Certificate and /media/ route) for CI. Asks for what is
                               missing, nothing with every argument given
k8s/                           everything that runs on the cluster
├── charts/typo3/              Helm chart (from upstream; added: imgproxy, connections to Solr and Keycloak)
├── charts/services/           Helm chart: the shared Solr and Keycloak (namespace kate-services)
├── services/keycloak-mariadb.yaml  Keycloak's MariaDB in kate-services
├── values/cluster.yaml        values for this cluster
├── platform/                  MariaDB, Valkey, Garage (S3), RWX volumes, per site namespace
└── bootstrap.sql              first pages for an empty database
kate-global.example.yaml       template for kate-global.yaml (git-ignored): DNS providers, wildcard, infrastructure:, the shared solr: and keycloak:, helm: for every site
LICENSE-typo3-k8s-starter      MIT license of the upstream project
.github/workflows/ci.yml       lint (PHP, shell, Helm, kubeconform), OpenTofu, base images + site image + smoke test
.github/workflows/base-image.yml  publishes the base image for PHP 8.5 and 8.4 (amd64, arm64): on change and weekly
.github/workflows/ci-image.yml    publishes the CI image (amd64, arm64): on change and weekly
.github/workflows/docs.yml     builds this documentation, publishes it to GitHub Pages
```

See [TYPO3 architecture](./typo3-architecture).

## Documentation

```
Documentation/
├── .vitepress/config.mts   site config, navigation
├── index.md                start page
├── guide/                  how-to pages
└── reference/              settings, architecture, files
```

```sh
cd Documentation
npm install
npm run dev       # http://localhost:5173
npm run build     # static site in .vitepress/dist
```

Every push to `main` that touches `Documentation/` publishes the site to
[ochorocho.github.io/typo3-kate](https://ochorocho.github.io/typo3-kate/).

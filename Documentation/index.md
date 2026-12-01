---
layout: home

hero:
  name: TYPO3 Kate
  image:
    src: /logo.svg
    alt: Three connected cluster nodes, each holding a site
  text: TYPO3 sites on Kubernetes, one command each
  tagline: kate builds, deploys and runs TYPO3 v15 sites on a k3s cluster, with database, caches, S3, HTTPS and real-time push in place.
  actions:
    - theme: brand
      text: Deploy your first site
      link: /guide/typo3
    - theme: alt
      text: Set up the cluster
      link: /guide/getting-started

features:
  - title: One CLI for every site
    details: kate deploy builds the image, pushes it to the cluster registry and rolls out the Helm chart. kate new, status, logs, composer and password cover the rest.
    link: /guide/typo3#deploy
  - title: Each site in its own namespace
    details: A folder in projects/ is a site, with its own image, PHP version, database, Valkey, Garage S3 and domain. Settings and environment variables go in its kate.yaml.
    link: /reference/settings
  - title: A production setup
    details: The image and Helm chart from Benni Mack's typo3-k8s-starter. Frontend pods across the workers with an HPA, a separate backend, scheduler, messenger worker and Mercure hub.
    link: /reference/typo3-architecture
  - title: HTTPS and routing
    details: Gateway API on Traefik. A cluster CA for the node IPs, Let's Encrypt via cert-manager for real domains, wildcard certificates kept across rebuilds.
    link: /guide/public-access
  - title: Deploy from CI
    details: The same deploy runs in GitLab CI with the typo3-kate-ci image, from a site's own repository.
    link: /guide/gitlab-ci
  - title: See what runs
    details: The Headlamp dashboard, kubectl with a ready kubeconfig, and service status for Valkey, the messenger and Mercure in the TYPO3 backend.
    link: /guide/dashboard
---

## Using kate

```sh
./kate                                        # menu: deploy, new, status, remove
./kate new shop --domain shop.example.com     # a new site from the template
./kate deploy shop                            # build and roll out
./kate status                                 # every site and its state
./kate logs shop frontend -f                  # logs of a workload
./kate composer shop require vendor/package   # composer with the site's PHP version
./kate password shop --copy                   # backend password to the clipboard
```

Everything about sites, deploys, images and storage: [TYPO3 on the cluster](/guide/typo3).

## What runs in the cluster

| Layer | Tools |
|---|---|
| Kubernetes | k3s, Flannel, CoreDNS, metrics-server |
| Routing and TLS | Traefik with Gateway API, cert-manager, Let's Encrypt (DNS-01) |
| Storage | NFS (`ReadWriteMany`) for `fileadmin/`, local-path, Garage (S3) per site |
| Data | MariaDB via mariadb-operator, Valkey for sessions, locks and caches |
| Delivery | image registry on the master, Helm |
| TYPO3 | FrankenPHP image, frontend, backend, scheduler, messenger, Mercure |
| Insight | Headlamp dashboard, health checks under `/_health/` |

How the pieces fit together: [How it works](/reference/architecture) and [TYPO3 architecture](/reference/typo3-architecture).

## Setting up the cluster

The cluster itself is a one-time step, in a separate repository, [kate-infrastructure](https://git.ochorocho.dev/ochorocho/kate-infrastructure): OpenTofu creates three Ubuntu VMs (one master, two workers), installs k3s and the platform above, and writes a kubeconfig. It runs on an Apple Silicon Mac, an Odroid H2 with KVM, or a Raspberry Pi 5 (prepared, untested). Start with [Getting started](/guide/getting-started).

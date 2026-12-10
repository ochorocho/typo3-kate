# Settings: kate-global.yaml and kate.yaml

Two files hold your settings:

| File | Holds | In git |
|---|---|---|
| `kate-global.yaml` in the repository root | the cluster: DNS providers' credentials, Let's Encrypt wildcard, where kate-infrastructure is, the shared Solr and Keycloak, Helm values for every site | no (git-ignored), template `kate-global.example.yaml`. Before, it was called `kate.yaml`: `./kate` stops until you rename it |
| `projects/<name>/kate.yaml` | one site: domain, Let's Encrypt environment, namespace, node IPs, backend admin, its Helm values | only for `projects/kate` and `projects/_example`; your own sites stay local |

The cluster itself (Let's Encrypt issuers, SSH keys, OpenTofu state) has its own `settings.yaml` in [kate-infrastructure](https://git.ochorocho.dev/ochorocho/kate-infrastructure), described in its `settings.example.yaml`.

Every setting is optional. Without `kate-global.yaml` the cluster runs on IP addresses with its own CA; without a site's `kate.yaml` the site gets the defaults below (and, having no domain, answers on the node IPs).

### Where the files are

| File | Default path | Another path |
|---|---|---|
| `kate-global.yaml` | the repository root, next to `./kate` | `KATE_CONFIG=<path> ./kate …` |
| kate-infrastructure | `../kate-infrastructure`, next to the typo3-kate checkout | `infrastructure:` in `kate-global.yaml`, or `KATE_INFRA=<path> ./kate …` (wins). `./kate` reads `kubeconfig` and the registry (`tofu output -raw registry`) from there |
| a site's `kate.yaml` | `projects/<name>/kate.yaml` | `./kate deploy --site-config=<file>` reads the settings from `<file>` instead, e.g. one file per environment. Without a site name or `--site-dir`, the current folder is then the site. Otherwise the file is `kate.yaml` in the site's folder. To use another folder: `./kate deploy` in a folder with a `kate.yaml`, `./kate deploy --site-dir` (the current directory, with or without `kate.yaml`) or `./kate deploy --site-dir=<path>`. The site is then named after the folder, unless you pass a name: `./kate deploy <name> --site-dir=<path>` |

```sh
KATE_CONFIG=~/secrets/kate-global.yaml ./kate deploy shop     # cluster settings from elsewhere
cd ~/sites/shop && ~/typo3-kate/kate deploy                    # the site in ~/sites/shop (it has a kate.yaml)
./kate deploy shop --site-dir=../sites/shop-staging            # the folder shop-staging, deployed as the site shop
./kate deploy shop-staging --site-dir=../sites/shop --site-config=../sites/shop/staging.yaml   # the same code, other settings
```

`--site-config` gives a file that must exist. Without it, a site's missing `kate.yaml` just means the defaults. With two settings files for one site, give each its own site name or `namespace:`. Otherwise both deploy into the same namespace.

Only `deploy` takes `--site-dir` and `--site-config`. The other site commands (`password`, `logs`, `reprocess`, `remove`, `garage`) find a site in `projects/<name>/` only.

## `kate-global.yaml`

```sh
cp kate-global.example.yaml kate-global.yaml && chmod 600 kate-global.yaml   # it holds the DNS token
```

| Setting | Default | Read by | |
|---|---|---|---|
| `acme.providers.<name>` | none | `./kate` | DNS providers for DNS-01, each under a name of your choice: Hetzner, Cloudflare, Route 53, DigitalOcean or RFC2136, see [DNS providers](#dns-providers). The same providers go into kate-infrastructure's `settings.yaml`, which stores the credentials in the cluster (Secret `dns-<name>` in `cert-manager`) |
| `acme.defaultProvider` | `hetzner`, else the only provider | `./kate` | the provider for sites without `acme.provider` (needed with several providers and none called `hetzner`) |
| `acme.wildcard.domain` | none | `./kate deploy`, `status`, `dns` | one certificate for `*.<domain>`, shared by every site exactly one level below it; see [one certificate for all subdomains](../guide/public-access#one-certificate-for-all-subdomains-wildcard) |
| `acme.wildcard.environment` | `staging` | `./kate deploy` | `staging` or `production` for the wildcard certificate |
| `acme.wildcard.provider` | `acme.defaultProvider` | `./kate deploy`, `dns` | the DNS provider for the wildcard certificate |
| `solr.version` | `9.10` | `./kate deploy`, `services` | the `solr` image tag of the [shared Solr](../guide/services#solr). It must fit every site's EXT:solr (13.x: `9.10`, 14.x: `10.0`) |
| `keycloak.domain` | none | `./kate deploy`, `services` | the [shared Keycloak](../guide/services#keycloak)'s own domain, e.g. `auth.example.com`. Needed once a site uses Keycloak. It gets a certificate like a site, or uses the wildcard one if the domain is one level below `acme.wildcard.domain` |
| `keycloak.environment` | `staging` | `./kate deploy`, `services` | `staging` or `production` for Keycloak's own certificate |
| `keycloak.provider` | `acme.defaultProvider` | `./kate deploy`, `services` | the DNS provider that proves Keycloak's domain |
| `organisations.<name>` | none | `./kate deploy`, `services` | the same `solr:` and `keycloak:` settings for the services of another [organisation](../guide/organisations); the four rows above are those of `default` |
| `infrastructure` | `../kate-infrastructure` | `./kate` | path to the kate-infrastructure checkout, relative to the typo3-kate root. `KATE_INFRA` wins |
| `helm` | `{}` | `./kate deploy` | Helm values for every site, see [order of the Helm values](#order-of-the-helm-values) |

The Let's Encrypt ClusterIssuers come from the `acme:` section of kate-infrastructure's `settings.yaml`: OpenTofu creates them as long as that section exists, and every `tofu apply` then needs the providers' credentials. `./kate` needs the same providers here, so with Let's Encrypt the credentials are in both files. `domain` and `acme.environment` belong in each site's `kate.yaml`, not here.

`ssh:` and `state:` are no longer read here: they moved to kate-infrastructure's `settings.yaml` (see its `settings.example.yaml`).

### Full example

```yaml
infrastructure: ../kate-infrastructure

acme:
  defaultProvider: hetzner
  providers:
    hetzner:
      type: hetzner
      token: "your-hetzner-token"   # plain ASCII quotes
    cloudflare:
      type: cloudflare
      apiToken: "your-cloudflare-token"
  wildcard:
    domain: example.com             # *.example.com for shop.example.com, blog.example.com, …
    environment: production         # staging while you try things out
    provider: hetzner

solr:
  version: "9.10"                   # the sites' EXT:solr 13
keycloak:
  domain: auth.example.com          # one level below the wildcard: uses its certificate

helm:                               # every site
  typo3:
    mailFrom: noreply@example.com
```

## `projects/<name>/kate.yaml`

`./kate new <name>` writes it from `projects/_example/kate.yaml`.

### Environment variables

String values can come from the environment, e.g. from CI/CD variables:

```yaml
domain: ${SITE_DOMAIN}
acme:
  environment: ${ACME_ENVIRONMENT:-staging}
helm:
  typo3:
    mailFrom: "noreply@${SITE_DOMAIN}"
```

| Written | Becomes |
|---|---|
| `${VAR}` | the variable's value. If it is unset, `./kate` stops and names it. Set to empty, it is empty |
| `${VAR:-default}` | the value, or `default` if the variable is unset or empty |
| `$$` | a single `$`, e.g. `"costs $$5"` |

This applies to every `./kate` command that reads the site (`deploy`, `status`, `password`, `logs`, …), so set the variables on your machine too. It also applies to the file given with `--site-config`. Only values are expanded, not keys. A value written with a variable is always a string. `./kate`'s own switches accept that, e.g. `nodeIPs: ${NODE_IPS:-false}`. Helm values that must be a number or a boolean, e.g. `replicaCount`, don't: write those without a variable. Keep secrets out anyway: the file goes into the image as written.

`kate-global.yaml` is read as written, without variables.

| Setting | Default | |
|---|---|---|
| `domain` | none | public hostname. The site gets its own Gateway and certificate, or uses the wildcard one if the domain is one level below `acme.wildcard.domain`. Without a domain the site answers on the node IPs |
| `acme.environment` | `staging` | `staging` or `production` for the site's own certificate. Ignored for a site under the wildcard |
| `acme.provider` | `acme.defaultProvider` | the DNS provider (a name from `acme.providers` in `kate-global.yaml`) that proves the site's domain. Ignored for a site under the wildcard, which uses `acme.wildcard.provider` |
| `organisation` | `default` | the [organisation](../guide/organisations) the site belongs to: its Solr and Keycloak are for its sites only. A deployed site can only move while it has no cores or realms in the old one |
| `namespace` | the folder name | Kubernetes namespace: the site's own. Not `org-*` either. Not one of the cluster's (`kube-*`, `default`, `kate-services`, `gateway-system`, `cert-manager`, …), and `./kate deploy` refuses a namespace that exists already without being a site's. `projects/kate` keeps `typo3` from before `projects/` existed |
| `nodeIPs` | `false` | also answer on `https://<node-ip>/` with the cluster CA. One site only; always `true` without a domain |
| `imgproxy.enabled` | `false` | process images with [imgproxy](../guide/typo3#images-imagemagick-or-imgproxy) instead of ImageMagick. Needs a `domain` and `ochorocho/kate-imgproxy` in the site's `composer.json` |
| `solr.enabled` | `false` | use the [shared Solr](../guide/services#solr). Needs the cores file and EXT:solr in the image. Its version is `solr.version` in `kate-global.yaml` |
| `solr.config` | `.ddev/typo3-solr/config.yaml` | the cores file (format of ddev-typo3-solr), relative to the site. Core names are unique in the site's organisation |
| `keycloak.enabled` | `false` | use the [shared Keycloak](../guide/services#keycloak) on `keycloak.domain` of `kate-global.yaml` |
| `keycloak.import` | `.ddev/keycloak/import` | folder with realm exports (`*.json`), relative to the site. Each realm is created once; realm names are unique in the site's organisation |
| `keycloak.realm` | none | the realm TYPO3 logs in with: sets `KEYCLOAK_REALM` and `KEYCLOAK_ISSUER`. The realm named like the organisation is [shared by all its sites and apps](../guide/services#one-login-for-all-apps-the-organisation-s-realm) |
| `keycloak.access` | none | `<client id>: <group>`: only the group's members (and its subgroups') log in to that client of `keycloak.realm`; the others are denied by Keycloak |
| `garage.ui` | `false` | Garage's [web admin](../guide/typo3#garage-ui) and admin API (port 3903), opened with `./kate garage <site>`. With `false`, Garage doesn't listen on the admin port at all; switching restarts Garage |
| `php` | `8.5` | PHP version: `8.5` or `8.4`, the versions with a prebuilt base image. The site's composer packages must allow it (TYPO3 v15 needs 8.5) |
| `admin.username` | `admin` | backend user the first install creates (letters, digits, `. _ @ -`). Changing it later has no effect on an installed site |
| `admin.email` | `admin@typo3-kate.local` | that user's email address |
| `helm` | `{}` | Helm values of this site, applied last |

`./kate deploy` refuses a namespace another site owns, a domain another site (or Keycloak) uses, a second site on the node IPs, and a Solr core or Keycloak realm another site has.

### Full example

```yaml
domain: shop.example.com
acme:
  environment: production
  provider: cloudflare
namespace: shop
nodeIPs: false
php: "8.4"                        # e.g. a TYPO3 v14 site
imgproxy:
  enabled: true                     # composer require ochorocho/kate-imgproxy:@dev
garage:
  ui: true                          # ./kate garage shop
solr:
  enabled: true                     # cores from .ddev/typo3-solr/config.yaml
keycloak:
  enabled: true                     # realms from .ddev/keycloak/import
  realm: shop
admin:
  username: jochen
  email: jochen@example.com

helm:
  # TYPO3 scheduler, cron syntax in UTC
  scheduler:
    schedule: "*/5 * * * *"
  # Messenger worker: a list replaces the chart's command as a whole
  messenger:
    command:
      - vendor/bin/typo3
      - messenger:consume
      - doctrine
      - --time-limit=3600
      - --memory-limit=256M
  # a smaller site: one frontend pod, no autoscaling, no Mercure
  frontend:
    replicaCount: 1
    autoscaling:
      enabled: false
    pdb:
      enabled: false
  mercure:
    enabled: false
```

## DNS providers

The cluster isn't reachable from the internet, so Let's Encrypt can't check a site over HTTP; cert-manager proves the domain with a TXT record at its DNS provider instead (DNS-01). Each provider in `acme.providers` gets its credentials into a Secret in `cert-manager` and a solver in both ClusterIssuers (`letsencrypt`, `letsencrypt-staging`) for Certificates labelled `typo3-kate/dns-provider: <name>`; `./kate deploy` sets that label from the site's `acme.provider`. The default provider also takes Certificates without a label, such as those from before `acme.providers`.

The domain must be in a zone that the credentials may edit. Add or change a provider in both `kate-global.yaml` and kate-infrastructure's `settings.yaml`, run `tofu apply` in kate-infrastructure, then `./kate deploy` the sites that use it.

| `type` | Settings | Credentials |
|---|---|---|
| `hetzner` | `token` | Hetzner Console → project → Security → API tokens, Read & Write. Uses the official Hetzner webhook for cert-manager |
| `cloudflare` | `apiToken` | Cloudflare → My Profile → API Tokens → "Edit zone DNS" template (Zone:DNS:Edit, Zone:Read) for the zones |
| `route53` | `region`, `accessKeyId`, `secretAccessKey`, optional `hostedZoneId` | an IAM user with `route53:GetChange`, `route53:ChangeResourceRecordSets`, `route53:ListResourceRecordSets` and `route53:ListHostedZonesByName` |
| `digitalocean` | `token` | DigitalOcean → API → Tokens, with write access to domains |
| `rfc2136` | `nameserver` (`host:port`), `tsigKeyName`, `tsigSecret` (base64), optional `tsigAlgorithm` (default `HMACSHA256`) | a TSIG key the DNS server accepts for dynamic updates of the zone (BIND, PowerDNS, Knot, many hosters) |

```yaml
acme:
  providers:
    hetzner:
      type: hetzner
      token: "…"
    cloudflare:
      type: cloudflare
      apiToken: "…"
    aws:
      type: route53
      region: eu-central-1
      accessKeyId: "AKIA…"
      secretAccessKey: "…"
      hostedZoneId: "Z0123456789"     # optional, else found by the domain
    digitalocean:
      type: digitalocean
      token: "…"
    bind:
      type: rfc2136
      nameserver: "203.0.113.53:53"
      tsigKeyName: kate.
      tsigAlgorithm: HMACSHA256
      tsigSecret: "…"
```

`tofu apply` in kate-infrastructure refuses a provider without a known `type`, one with missing settings (and names them), and several providers without `defaultProvider` when none is called `hetzner`. `./kate deploy` refuses a site whose `acme.provider` isn't defined.

`./kate dns` creates the wildcard DNS record only at Hetzner; with another provider for the wildcard, create the A record `*.<domain>` there yourself.

Other providers (deSEC, INWX, OVH, Gandi, …) exist as cert-manager webhooks like Hetzner's; adding one means a solver type in kate-infrastructure's `dns.tf` and its webhook chart in `templates/cert-manager.yaml.tftpl`.

## Order of the Helm values

`./kate deploy` passes these to `helm upgrade --install`, the last one wins:

1. `k8s/values/cluster.yaml`: the defaults for this cluster
2. `helm:` in `kate-global.yaml`: every site
3. what `./kate values` derives from the site's domain: media and Mercure URLs, where the HTTPRoute attaches, its hostnames, and the hosts TYPO3 answers for (`typo3.trustedHostsPattern`: the domain, plus the nodes' addresses for the site on the node IPs)
4. `helm:` in `projects/<name>/kate.yaml`: this site

Lists are replaced, not merged: to change one option of the messenger command, give the whole command. Any value of `k8s/charts/typo3/values.yaml` can be set.

## Not in these files

- the host and VM sizes: the `*.tfvars` in kate-infrastructure (see its [Variables](https://git.ochorocho.dev/ochorocho/kate-infrastructure/-/blob/main/docs/variables.md))
- what the PHP runtime contains: `docker/base.Dockerfile`, published as `ghcr.io/ochorocho/typo3-kate-base:<version>`
- passwords and keys of a site: generated by `./kate deploy` into the site's Secrets (`./kate password <name>` shows the backend login)
- saved certificate copies: `~/.local/state/typo3-kate/certificates/` (`./kate certificates`) and the namespace `typo3-kate-certificates` in the cluster
- environment variables of `./kate`: `KATE_CONFIG` (`kate-global.yaml` somewhere else), `KATE_INFRA` (the kate-infrastructure checkout), `KUBECONFIG` (default `<infrastructure>/kubeconfig`), `REGISTRY` (default `tofu -chdir=<infrastructure> output -raw registry`; set, tofu isn't needed), `RELEASE`, `IMAGE_TAG` (default: the site's git commit). A site outside `projects/`: `./kate deploy --site-dir` (the current directory) or `--site-dir=<path>` (see [Deploy from GitLab CI](../guide/gitlab-ci))

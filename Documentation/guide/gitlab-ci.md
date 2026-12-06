# Deploy from GitLab CI

A site can live in a repository of its own and be deployed by GitLab CI. The image `ghcr.io/ochorocho/typo3-kate-ci` has `./kate`, `k8s/`, the site Dockerfile, `config/system/` and `packages/`, plus the tools: docker with buildx, kubectl, helm, jq, yq and gum. In the site's checkout the job runs `kate deploy`, which works the same on your machine.

## The site repository

The repository holds what `projects/<name>/` holds in typo3-kate:

```
kate.yaml                     domain, acme.environment, namespace, helm: (no secrets)
composer.json, composer.lock  path repositories ../../packages/* (shared) and packages/* (its own) both work
config/sites/
config/system/additional.php  optional: the site's own TYPO3 settings, kubernetes.php runs after it (see the TYPO3 guide)
packages/                     the site's own extensions, if any
```

A DDEV project can be deployed as it is: the image build replaces its `config/system/` with typo3-kate's shared one, except its `additional.php`. That one stays and `kubernetes.php` runs after it, so the cluster's settings win. Its `settings.php` doesn't run in the cluster.

`kate deploy` without a site name deploys the current directory when it has a `kate.yaml`; `--site-dir` does the same without one, `--site-dir=<path>` deploys another folder. The site name is the folder's name, which in GitLab CI is the project name. To use a different name, pass it: `kate deploy my-site --site-dir` (with a name, `kate deploy` looks in `projects/` unless `--site-dir` is given). A name must be lowercase letters, digits and dashes. It names the image and, unless `namespace:` says otherwise, the namespace.

Its `kate.yaml` can take values from CI/CD variables, e.g. `domain: ${SITE_DOMAIN}` (see [Environment variables](../reference/settings#environment-variables)). The site's settings are `kate.yaml` at the root of the site's folder, or the file given with `--site-config=<file>`, e.g. one per environment. If the site sits in a subfolder of the repository, pass its path and the name: `kate deploy $CI_PROJECT_NAME --site-dir=site/`. Without a name the site would be called `site`, after the folder. The cluster-wide `kate-global.yaml` comes from `KATE_CONFIG` (see below). Inside the image, its default path is `/opt/kate/kate-global.yaml`. See [Where the files are](../reference/settings#where-the-files-are).

The image is built with the site as its own build context. `.git`, `vendor/`, `public/`, `var/`, `node_modules/` and `.ddev/` stay out of it.

## CI/CD variables

Set them under **Settings → CI/CD → Variables**. Mark the secret ones *Masked* and *Protected*.

| Variable | Type | Value |
|---|---|---|
| `KUBECONFIG` | File | `kubeconfig` from `tofu apply` in kate-infrastructure (the cluster admin's), or better the one of the site's organisation, which reaches only that organisation's namespaces: `./kate org kubeconfig <organisation>`, see [Organisations](./organisations#deploy-credentials-for-one-organisation) |
| `REGISTRY` | Variable | `<master-ip>:30500`, the cluster registry (`tofu output -raw registry`). When it is set, the job doesn't need tofu or kate-infrastructure |
| `KATE_CONFIG` | File | optional: `kate-global.yaml` with the DNS provider tokens. Needed for a site with its own certificate. Without it, a site under the cluster's wildcard certificate uses that one. Any path works, e.g. `ci/kate-global.yaml` for a file in the repository without secrets |
| `COMPOSER_AUTH` | Variable (masked) | optional: logins for private Composer repositories, the content of an `auth.json` (e.g. `{"http-basic":{"example.com":{"username":"…","password":"…"}}}`). The image build gets it as a BuildKit secret, so it is in no image layer |
| `IMAGE_TAG` | Variable | optional: the image tag. Default: the site repository's commit. The release always uses the digest |

The runner has to reach the master on port 6443 (Kubernetes API) and 30500 (registry, plain HTTP). If it can't reach the API, `./kate` tries an SSH tunnel as `ubuntu@<master-ip>`. That only works with a key the nodes accept (`ssh:` in kate-infrastructure's `settings.yaml`) and a running ssh-agent in the job.

## .gitlab-ci.yml

With Docker-in-Docker (a runner with `privileged = true`):

```yaml
deploy:
  stage: deploy
  image: ghcr.io/ochorocho/typo3-kate-ci:latest
  services:
    - name: docker:29-dind
      alias: docker
  variables:
    DOCKER_HOST: tcp://docker:2376
    DOCKER_TLS_CERTDIR: /certs
    DOCKER_CERT_PATH: /certs/client
    DOCKER_TLS_VERIFY: "1"
  # one deploy of this site at a time
  resource_group: kate-$CI_PROJECT_NAME
  # buildx can't create a builder from the DOCKER_* TLS variables
  # ("could not create a builder instance with TLS data loaded from
  # environment"): move the connection into a context and drop them
  before_script:
    - >
      docker context create dind
      --docker "host=${DOCKER_HOST},ca=${DOCKER_CERT_PATH}/ca.pem,cert=${DOCKER_CERT_PATH}/cert.pem,key=${DOCKER_CERT_PATH}/key.pem"
    - docker context use dind
    - unset DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
  script:
    - kate deploy
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
```

`./kate deploy` creates its builder with `docker buildx create`, which refuses TLS settings given as `DOCKER_*` variables. Hence the context in `before_script:`; a job with a `before_script:` of its own needs these lines too.

On an executor that already has a Docker daemon (for example a socket mounted into the job), drop `services:`, the `DOCKER_*` variables and the `before_script:`, or set `DOCKER_HOST` to that daemon (a plain `tcp://` or `unix://` address without TLS works without a context).

`./kate deploy` creates a BuildKit builder (`docker-container` driver) that may push to the plain-HTTP registry. It builds for the architecture of the cluster nodes. If the runner has a different architecture, register QEMU before the deploy:

```yaml
  script:
    - docker run --privileged --rm tonistiigi/binfmt --install all
    - kate deploy
```

A deploy that only rolls out the current image again:

```yaml
  script:
    - kate deploy --no-build
```

Only `deploy` takes `--site-dir` and `--site-config`. The other site commands (`password`, `logs`, `reprocess`, `remove`) find a site in `projects/` and run from a typo3-kate checkout.

## Full example

This example uses every option. Each job extends `.kate`, which holds the image, Docker-in-Docker and the settings. Remove what you don't need: only `kate deploy` and the CI/CD variables `KUBECONFIG` and `REGISTRY` are required.

```yaml
stages:
  - deploy

.kate:
  stage: deploy
  # :latest follows main; a dated tag (:<YYYYMMDD>) pins ./kate, the chart and the tools
  image: ghcr.io/ochorocho/typo3-kate-ci:latest
  services:
    - name: docker:29-dind
      alias: docker
  variables:
    # Docker-in-Docker with TLS (moved into a context in before_script)
    DOCKER_HOST: tcp://docker:2376
    DOCKER_TLS_CERTDIR: /certs
    DOCKER_CERT_PATH: /certs/client
    DOCKER_TLS_VERIFY: "1"
    # Set as CI/CD variables, not here:
    #   KUBECONFIG   (File)  kubeconfig from kate-infrastructure
    #   REGISTRY             <master-ip>:30500
    #   KATE_CONFIG  (File)  kate-global.yaml, for a site with a domain
    # Optional, with their defaults:
    # IMAGE_TAG: $CI_COMMIT_SHORT_SHA             # default: the checkout's commit
    # RELEASE: typo3                              # name of the Helm release
    # BASE_IMAGE: ghcr.io/ochorocho/typo3-kate-base  # runtime base, :<php>[-imgproxy] is added
    # KATE_CONFIG: ci/kate-global.yaml            # instead of the File variable: a file without secrets
  # One deploy of this site at a time; a running deploy is never cancelled
  resource_group: kate-$CI_PROJECT_NAME
  interruptible: false
  # Certificates, MariaDB and the Helm rollout (up to 15 minutes) on a first deploy
  timeout: 45m
  before_script:
    # buildx can't create a builder from the DOCKER_* TLS variables
    - >
      docker context create dind
      --docker "host=${DOCKER_HOST},ca=${DOCKER_CERT_PATH}/ca.pem,cert=${DOCKER_CERT_PATH}/cert.pem,key=${DOCKER_CERT_PATH}/key.pem"
    - docker context use dind
    - unset DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
    # Only if the runner's architecture differs from the cluster nodes'
    - docker run --privileged --rm tonistiigi/binfmt --install all
  environment:
    name: production
    url: https://www.example.com            # the domain from the site's kate.yaml

# Build a new image and deploy it, on every commit to the default branch and on tags
deploy:
  extends: .kate
  script:
    # The checkout has a kate.yaml, so it is the site, named after the project:
    - kate deploy
    # The same, spelled out:
    # - kate deploy --site-dir
    # Another name than the project (image, and namespace unless kate.yaml sets one):
    # - kate deploy my-site --site-dir
    # The site in a subfolder of the repository:
    # - kate deploy $CI_PROJECT_NAME --site-dir=site/
    # The settings from another file than kate.yaml (e.g. per environment):
    # - kate deploy $CI_PROJECT_NAME-staging --site-config=deploy/staging.yaml
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
    - if: $CI_COMMIT_TAG

# Roll out the deployed image again (e.g. after a change to the cluster), by hand
redeploy:
  extends: .kate
  script:
    - kate deploy --no-build
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
      when: manual
```

| Option | Where | What it does |
|---|---|---|
| `kate deploy` | script | deploys the current folder if it has a `kate.yaml`, named after the folder |
| `<site>` | script | the site's name, instead of the folder's. It names the image and, unless `namespace:` in `kate.yaml` says otherwise, the namespace |
| `--site-dir`, `--site-dir=<path>` | script | the current folder (also without a `kate.yaml`), or another one |
| `--site-config=<file>` | script | the site's settings from `<file>` instead of its `kate.yaml`. Without a name or `--site-dir`, the current folder is the site |
| `--no-build` | script | no new image: roll out the deployed one again |
| `KUBECONFIG` | CI/CD variable (File) | the cluster. Required |
| `REGISTRY` | CI/CD variable | `<master-ip>:30500`, where the image is pushed. Required in CI |
| `KATE_CONFIG` | CI/CD variable (File) or `variables:` | path to `kate-global.yaml`: DNS provider tokens, wildcard certificate, `helm:` for every site. Needed for a site with a domain |
| `IMAGE_TAG` | `variables:` | the image's tag. Default: the checkout's commit. The release uses the digest either way |
| `RELEASE` | `variables:` | the Helm release name. Default: `typo3`. Change it only together with every other place that deploys the site |
| `BASE_IMAGE` | `variables:` | the runtime base image without its tag. Default: `ghcr.io/ochorocho/typo3-kate-base` |

## With the GitLab agent (KAS)

With the [GitLab agent for Kubernetes](https://docs.gitlab.com/user/clusters/agent/ci_cd_workflow/), the job reaches the Kubernetes API through GitLab (KAS) instead of port 6443 on the master. This hasn't been tried with `./kate` yet, so check the points under [Limits](#limits) with a first deploy.

### Setup

1. Install the agent (`agentk`) in the cluster and register it in a GitLab project, as GitLab's docs describe.
2. In that agent project, allow the site's project in `.gitlab/agents/<agent-name>/config.yaml`:

   ```yaml
   ci_access:
     projects:
       - id: path/to/site/project
     # or every project of a group:
     # groups:
     #   - id: path/to/group
   ```

   The change takes a minute or two to arrive.
3. In the site project, **don't** set a `KUBECONFIG` variable. GitLab gives every authorized job a kubeconfig and puts its path in `$KUBECONFIG`, which `./kate` reads already. `REGISTRY` and `KATE_CONFIG` stay as in [CI/CD variables](#ci-cd-variables).
4. Choose the agent's context before the deploy. No variable does this for a plain job: `KUBE_CONTEXT` only applies to Auto DevOps.

```yaml
deploy:
  extends: .kate            # from the full example above
  before_script:
    # the agent's context: <path/to/agent/project>:<agent-name>
    # (kubectl config get-contexts lists them)
    - kubectl config use-context path/to/agent/project:kate
    # Docker-in-Docker as in the full example
    - >
      docker context create dind
      --docker "host=${DOCKER_HOST},ca=${DOCKER_CERT_PATH}/ca.pem,cert=${DOCKER_CERT_PATH}/cert.pem,key=${DOCKER_CERT_PATH}/key.pem"
    - docker context use dind
    - unset DOCKER_HOST DOCKER_TLS_VERIFY DOCKER_CERT_PATH
  script:
    - kate deploy
```

A job's own `before_script:` replaces the one from `.kate`, so it has to repeat the Docker lines.

### Limits

- **The registry is still reached directly.** KAS only forwards Kubernetes API calls. The image push goes from the runner to `REGISTRY` (`<master-ip>:30500`, plain HTTP). The runner still needs that port, only 6443 is no longer needed.
- **`kubectl exec`.** `./kate deploy` uses it to serve the Garage bucket, to check and fill the database on a first install, and to flush the cache afterwards. Older GitLab versions didn't support `exec` through the agent. The current docs no longer list it as unsupported, but don't confirm it either. If the deploy stops at `garage bucket website` or the database check, this is why.
- **Permissions.** By default a job has the rights of the service account the agent was installed with. `./kate deploy` needs these cluster-wide:
  - creating and labelling namespaces
  - reading nodes
  - Gateways, Certificates and ReferenceGrants, including in `gateway-system`
  - the CoreDNS ConfigMap in `kube-system`, for sites with imgproxy
  - the mariadb-operator resources
  - Secrets, Pods, StatefulSets and Helm releases in the site's namespace
  - Secrets in `typo3-kate-certificates`, the cluster's certificate copies

  With impersonation (`access_as: ci_job` in the agent config), grant these to the job identity, the group `gitlab:ci_job`, yourself.
- **No SSH fallback.** If the API check (`/readyz`) fails through KAS, `./kate` tries an SSH tunnel to the master, which can't work with the agent's kubeconfig. The error then says the cluster isn't reachable, not even through SSH: check the context and `ci_access` first.
- **kubectl 1.27.0 and 1.27.1** return HTTP 426 errors through KAS. The image has a newer kubectl.

## What differs from a deploy on your machine

- **Certificate copies:** `./kate` keeps a copy of each issued certificate in the cluster (namespace `typo3-kate-certificates`) and on the machine that deploys (see [Certificates across rebuilds](./public-access#certificates-across-rebuilds)). A CI job uses the cluster's copy, so a new namespace gets its certificate back without a new order. A CI job forgets its own copies, though, so after a **cluster rebuild** the CI deploy orders new certificates. That counts against Let's Encrypt's limit of 5 per week. Deploy from your machine once after a rebuild. Don't cache the directory in CI: it holds private keys.
- **New certificates for every deploy?** Let's Encrypt only issues one when a site has no certificate yet, not on every deploy. Two things cause new orders anyway:
  - **The same site deployed from CI and from your machine with different settings.** Without `KATE_CONFIG`, a CI deploy uses the wildcard certificate that is already in the cluster (`gateway-system/wildcard`), like a deploy with `acme.wildcard`. With a `kate-global.yaml` that has no `acme.wildcard`, the site gets a certificate of its own. The next deploy with the wildcard removes it again, and so on. Give CI the same `kate-global.yaml` as your machine, or none.
  - **A site name that changes between jobs.** The name is the checkout folder's, and some executors use a different folder per job. A new name means a new namespace, and so a new, empty database. The certificate comes back from the cluster's copy. Pass the name: `kate deploy $CI_PROJECT_NAME --site-dir`, or set `namespace:` in the site's `kate.yaml`.
- **Interactive questions:** the job has no terminal, so `./kate` asks nothing. A missing value stops it with a message instead.
- **Composer:** the image build runs `composer install` from `composer.lock`. Packages from private repositories need the `COMPOSER_AUTH` variable; a job has no `auth.json`. Jobs of your own that run Composer (e.g. for assets) read the same variable.

## The image

`docker/ci.Dockerfile`, published by `.github/workflows/ci-image.yml` for linux/amd64 and linux/arm64 as `:latest`, `:<YYYYMMDD>` and `:sha-<commit>`. It is rebuilt on every change to `kate`, `k8s/`, `docker/`, `config/system/` or `packages/`, and once a week. Pin a dated tag to keep a known version of `./kate` and the chart. The tool versions and their checksums are at the top of the Dockerfile.

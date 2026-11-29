# Deploy from GitLab CI

A site can live in a repository of its own and be deployed by GitLab CI. The image `ghcr.io/ochorocho/typo3-kate-ci` has `./kate`, `k8s/`, the site Dockerfile, `config/system/` and `packages/`, plus the tools: docker with buildx, kubectl, helm, jq, yq and gum. The job adds the site and runs `./kate deploy`, the same as on your machine.

## The site repository

The repository holds what `projects/<name>/` holds in typo3-kate:

```
kate.yaml                     domain, acme.environment, namespace, helm: (no secrets)
composer.json, composer.lock  path repositories ../../packages/* (shared) and packages/* (its own) both work
config/sites/
packages/                     the site's own extensions, if any
```

`kate-ci` copies the checkout to `/opt/kate/projects/<site>` (without `.git`, `vendor/`, `public/` and `var/`) and runs `kate <command> <site>`. The site name comes from `KATE_SITE`, or else from the GitLab project name. It must be lowercase letters, digits and dashes.

## CI/CD variables

Set them under **Settings → CI/CD → Variables**. Mark the secret ones *Masked* and *Protected*.

| Variable | Type | Value |
|---|---|---|
| `KUBECONFIG` | File | `infra/kubeconfig` from `tofu apply` |
| `REGISTRY` | Variable | `<master-ip>:30500`, the cluster registry (`tofu output -raw registry`). When it is set, the job doesn't need tofu or infra/'s state |
| `KATE_CONFIG` | File | optional: the root `kate.yaml` with the DNS provider tokens. Needed for a site with a domain |
| `KATE_SITE` | Variable | optional: the site name, if the project name doesn't fit |
| `IMAGE_TAG` | Variable | optional: the image tag. Default: `$CI_COMMIT_SHORT_SHA`. The release always uses the digest |

The runner has to reach the master on port 6443 (Kubernetes API) and 30500 (registry, plain HTTP). If it can't reach the API, `./kate` tries an SSH tunnel as `ubuntu@<master-ip>`. That only works with a key the nodes accept (`ssh.authorizedKeys` in `kate.yaml`) and a running ssh-agent in the job.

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
    - kate-ci deploy
  rules:
    - if: $CI_COMMIT_BRANCH == $CI_DEFAULT_BRANCH
```

`./kate deploy` creates its builder with `docker buildx create`, which refuses TLS settings given as `DOCKER_*` variables. Hence the context in `before_script:`; a job with a `before_script:` of its own needs these lines too.

On an executor that already has a Docker daemon (for example a socket mounted into the job), drop `services:`, the `DOCKER_*` variables and the `before_script:`, or set `DOCKER_HOST` to that daemon (a plain `tcp://` or `unix://` address without TLS works without a context).

`./kate deploy` creates a BuildKit builder (`docker-container` driver) that may push to the plain-HTTP registry. It builds for the architecture of the cluster nodes. If the runner has a different architecture, register QEMU before the deploy:

```yaml
  script:
    - docker run --privileged --rm tonistiigi/binfmt --install all
    - kate-ci deploy
```

A deploy that only rolls out the current image again:

```yaml
  script:
    - kate-ci deploy --no-build
```

Other site commands work the same way, e.g. `kate-ci reprocess` or `kate-ci logs migrations`.

## What differs from a deploy on your machine

- **Certificate copies:** `./kate` keeps a copy of each issued certificate in `~/.local/state/typo3-kate/certificates/` and restores it into a rebuilt cluster (see [Public domain & Let's Encrypt](./public-access)). A CI job forgets these copies, so after a cluster rebuild the CI deploy orders new certificates. That counts against Let's Encrypt's limit of 5 per week. Deploy from your machine once after a rebuild. Don't cache the directory in CI: it holds private keys.
- **Interactive questions:** the job has no terminal, so `./kate` asks nothing. A missing value stops it with a message instead.
- **Composer:** the image build runs `composer install` from `composer.lock` and passes no `auth.json`, so packages from private repositories don't install.

## The image

`docker/ci.Dockerfile`, published by `.github/workflows/ci-image.yml` for linux/amd64 and linux/arm64 as `:latest`, `:<YYYYMMDD>` and `:sha-<commit>`. It is rebuilt on every change to `kate`, `k8s/`, `docker/`, `config/system/` or `packages/`, and once a week. Pin a dated tag to keep a known version of `./kate` and the chart. The tool versions and their checksums are at the top of the Dockerfile.

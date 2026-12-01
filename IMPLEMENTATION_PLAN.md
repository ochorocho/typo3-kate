# Optional services per site: Solr and Keycloak

## Stage S1: Settings and checks
**Goal**: kate.yaml keys solr.enabled/config, keycloak.enabled/import/realm; solr_check, keycloak_check; deploy box.
**Success Criteria**: invalid configs fail before connecting to the cluster; no extension is required.
**Tests**: shellcheck -x kate; ./kate deploy with broken ddev config / realm JSON.
**Status**: Complete

## Stage S2: Chart
**Goal**: Solr StatefulSet, Keycloak Deployment, Services, /auth/ route rule, NetworkPolicies, TYPO3 env vars, all gated.
**Success Criteria**: helm lint/template with each on/off; kate site unchanged with both off.
**Tests**: helm template diff, kubeconform.
**Status**: Complete

## Stage S3: Keycloak deploy wiring
**Goal**: Secret, optional MariaDB CRs, realm import ConfigMap, helm flags, summary.
**Success Criteria**: https://<domain>/auth/ serves Keycloak with public issuer.
**Tests**: live deploy.
**Status**: Complete in code; live check pending

## Stage S4: Solr sync
**Goal**: configsets from the site image into Solr, cores from .ddev/typo3-solr/config.yaml.
**Success Criteria**: first deploy restarts Solr once and creates cores; redeploy changes nothing.
**Tests**: live deploy.
**Status**: Complete in code (core flow rehearsed in Docker with EXT:solr 13.1.5 on Solr 9.10); live check pending

## Stage S5: CLI, CI, docs
**Goal**: ./kate solr, password --keycloak, logs, status, completion; CI render; guide/services.md.
**Success Criteria**: docs build; CI renders with both services on.
**Tests**: npm run docs:build, CI.
**Status**: Complete

# Several TYPO3 sites from one repository (projects/<name>/)

## Stage 1: Repository layout and image
**Goal**: projects/kate holds composer.json/lock, config/sites and kate.yaml; the image builds per project.
**Success Criteria**: `docker buildx build --build-arg PROJECT=kate` passes /_health/live and the settings.php check; vendor/bmack/k8s-health is a real directory.
**Tests**: CI image job with PROJECT=kate; composer validate per project.
**Status**: Complete

## Stage 2: ./kate deploy <project>
**Goal**: ./kate deploy reads projects/<p>/kate.yaml (namespace, domain, acme, nodeIPs); image per project; hostnames/parentRefs from ./kate values; tunnel port range; guards.
**Success Criteria**: helm template for kate equals today's routes plus the new parentRef.
**Tests**: helm template per project, shellcheck.
**Status**: Complete

## Stage 3: Per-project Gateway, Certificate and media route
**Goal**: ./kate manifests renders Gateway site, Certificate site, HTTPRoute media per namespace; ./kate deploy applies and waits.
**Success Criteria**: gateway/site Programmed, certificate/site Ready; kate unchanged.
**Tests**: kubeconform on rendered manifests; live checks on the Odroid.
**Status**: Complete in code; live check on the Odroid pending

## Stage 4: Infra stops owning the domain
**Goal**: no https-domain listener or Certificate site in infra; ACME issuers only need the token.
**Success Criteria**: tofu validate; public-gateway lists http/https only; kate still served.
**Tests**: tofu fmt/validate, live checks.
**Status**: Complete in code; tofu apply on the Odroid pending (after ./kate deploy kate)

## Stage 5: Second project, removal, docs
**Goal**: projects/_example, removal procedure, capacity note, docs updated.
**Success Criteria**: a second project deploys on its own domain without touching kate.
**Tests**: end-to-end on the Odroid (see plan).
**Status**: Complete in code; second site on the Odroid pending

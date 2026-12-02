# Shared Solr and Keycloak (namespace kate-services)

One Solr and one Keycloak for every site, replacing the per-site services.
Design: Helm chart k8s/charts/services, release `services` in namespace
kate-services; Keycloak on its own domain (keycloak.domain in
kate-global.yaml) with a realm per site; Solr core names unique across sites
(a core belongs to the site that created it); solr.version cluster-wide.

## Stage 1: Chart k8s/charts/services
**Goal**: Solr StatefulSet, Keycloak Deployment + its MariaDB (operator CRs), Services, HTTPRoute, NetworkPolicies (site namespaces labelled typo3-kate/site=true, Traefik).
**Success Criteria**: helm lint/template with each on/off; kubeconform passes.
**Tests**: CI render job.
**Status**: Complete

## Stage 2: TYPO3 chart connects instead of running them
**Goal**: typo3 chart drops its Solr/Keycloak workloads; env vars and egress point at kate-services.
**Success Criteria**: rendered site with solr+keycloak has no StatefulSet/Deployment for them, egress to kate-services.
**Tests**: helm template diff, kubeconform.
**Status**: Complete

## Stage 3: ./kate deploy wiring
**Goal**: services_up (namespace, Secret, routing + certificate for keycloak.domain, helm release), Solr sync into the shared Solr with core ownership, realm creation per site through kcadm with realm ownership; settings: solr.version and keycloak.domain/environment/provider in kate-global.yaml (from the release without the file).
**Success Criteria**: a core or realm of another site stops the deploy before anything changes; shellcheck clean.
**Tests**: shellcheck -x kate; live deploy.
**Status**: Complete in code; live deploy pending

## Stage 4: Commands
**Goal**: ./kate services [status|up|off|logs], ./kate solr and ./kate password --keycloak without a site, status column, remove drops the site's cores and realms, completion.
**Success Criteria**: help, completion and menu list them; shellcheck clean.
**Tests**: shellcheck -x kate; ./kate help.
**Status**: Complete in code; live check pending

## Stage 5: Docs and examples
**Goal**: guide/services.md, settings, files, example kate.yaml and kate-global.example.yaml.
**Success Criteria**: docs build; no per-site wording left.
**Tests**: npm run docs:build; grep.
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

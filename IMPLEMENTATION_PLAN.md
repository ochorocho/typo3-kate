# Organisations: apps and services that belong together

An organisation has apps (TYPO3 sites) and services (Solr, Keycloak). Its
services are for its apps only; nothing crosses to another organisation.

Design:
- A site names its organisation with `organisation:` in its kate.yaml.
  Without it: `default`, whose services stay in `kate-services`.
- Every namespace of an organisation carries the label
  `typo3-kate/organisation=<org>`: each app's own namespace (as today) and
  the organisation's services namespace `org-<org>`.
- The services' NetworkPolicies admit that label only. Core and realm names
  are unique per organisation.
- Organisation settings (`solr.version`, `keycloak.domain`, …) live in
  kate-global.yaml under `organisations.<org>`; without the file (CI) they
  come from the organisation's release.
- Deploy credentials per organisation: a ServiceAccount that can only touch
  namespaces with its organisation's label.

## Stage 1: Settings
**Goal**: `organisation:` in kate.yaml (name validated, default `default`), `organisations.<org>` in kate-global.yaml, namespaces `org-*` reserved, a deployed site can't change its organisation.
**Success Criteria**: load_project sets ORGANISATION and SERVICES_NAMESPACE; a site deployed for one organisation fails for another before anything changes.
**Tests**: shellcheck -x kate; ./kate values / manifests unchanged for a site without `organisation:`.
**Status**: Complete in code (settings lookup tested; the move check needs a live deploy). A site may still move while it has no cores or realms, so existing sites can get their organisation.

## Stage 2: Charts
**Goal**: services chart admits only its organisation's namespaces; typo3 chart takes the Solr and Keycloak addresses of the organisation's namespace.
**Success Criteria**: rendered with two organisations, each Solr/Keycloak policy selects only its own label; a site's env and egress point at `org-<org>`.
**Tests**: helm lint/template, kubeconform, CI render of two organisations.
**Status**: Complete

## Stage 3: ./kate deploy
**Goal**: services namespace, release, owners, sweep, Keycloak routing and certificate per organisation; the namespace label on deploy.
**Success Criteria**: two sites of different organisations with the same core name both deploy; a site of organisation A can't reach organisation B's Solr.
**Tests**: shellcheck; live deploy of two organisations.
**Status**: Complete in code; live deploy of two organisations pending

## Stage 4: Commands
**Goal**: `./kate services`, `./kate solr`, `./kate password --keycloak` take `--org` (asked when there are several); `./kate status` shows the organisation; removing an organisation's last app offers to remove its services; completion.
**Success Criteria**: help, completion and menu fit; every command works for `default` without `--org`.
**Tests**: shellcheck; both completions load.
**Status**: Complete (`./kate services` and `./kate status` run against the cluster; up/off/logs and the offer on remove not yet)

## Stage 5: Deploy credentials per organisation
**Goal**: `./kate org kubeconfig <org>`: a ServiceAccount in `org-<org>` whose kubeconfig can deploy and remove that organisation's apps and nothing else. One ValidatingAdmissionPolicy for all organisations: a request from `system:serviceaccounts:org-<org>` is only allowed in (or creating) a namespace labelled with that organisation.
**Success Criteria**: with organisation A's kubeconfig, `./kate deploy` of an A site works; reading a Secret in B's namespace, or labelling a namespace as B's, is denied.
**Tests**: live, with two organisations; `kubectl auth can-i` for both directions.
**Status**: Complete. Live: 24 access checks as the deployer of a test organisation (reads, namespaces, bindings, pod security) all as intended; a deploy with its kubeconfig ran through namespace, Secrets, platform, first install and the Helm release, and `./kate remove` worked with it. Not seen: the web pods serving (the cluster was full), a second organisation's deployer next to it, a site under the wildcard or with imgproxy.

## Stage 6: Docs and CI
**Goal**: services guide rewritten around organisations, settings reference, GitLab CI guide with the per-organisation kubeconfig; CI renders two organisations.
**Success Criteria**: docs build; ci green.
**Tests**: vitepress build; ci.yml.
**Status**: Not Started

Later, each on its own: a realm shared by an organisation's apps (single
sign-on), ResourceQuota per organisation, a registry that separates
organisations' images.

# Shared services: Solr & Keycloak

The cluster runs one of each for all sites of an [organisation](./organisations). Without organisations that is every site, in the namespace `kate-services`; this page describes that case, and every other organisation has the same in its own namespace `org-<name>`:

- [**Solr**](#solr) for search with EXT:solr
- [**Keycloak**](#keycloak) as an identity provider for single sign-on

A site uses them with a switch in `projects/<site>/kate.yaml`. The first site that switches one on starts it. Its setup comes from the same files as the DDEV add-ons [ddev/ddev-typo3-solr](https://github.com/ddev/ddev-typo3-solr) and [b13/ddev-keycloak](https://github.com/b13/ddev-keycloak), so a site that already uses them locally needs nothing new.

kate only runs the services and tells TYPO3 where they are through environment variables. It requires no TYPO3 extension. Connecting TYPO3 to them is the site's own configuration; the sections below show how, with the extension we recommend for each.

| | Solr | Keycloak |
|---|---|---|
| Switch per site | `solr.enabled: true` | `keycloak.enabled: true` |
| Cluster settings (`kate-global.yaml`) | `solr.version` | `keycloak.domain` (required), `keycloak.environment`, `keycloak.provider` |
| What a site brings | a cores file (`.ddev/typo3-solr/config.yaml`), EXT:solr in the site | realm exports (`.ddev/keycloak/import/*.json`), optional |
| What a site owns | its cores | its realms |
| Recommended extension | [`apache-solr-for-typo3/solr`](https://packagist.org/packages/apache-solr-for-typo3/solr) | `b13/sso-authentication` |
| Reachable at | inside the cluster only, `http://solr.kate-services.svc.cluster.local:8983/` | `https://<keycloak.domain>/` |
| Data | volume `data-solr-0` (5 GiB, node-local) | its own MariaDB `keycloak-mariadb` (2 GiB, node-local) |
| Admin | `./kate solr` | `https://<keycloak.domain>/admin/`, login from `./kate password --keycloak` |
| Memory | 768 MiB requested, 1 GiB limit | 512 MiB requested, 1 GiB limit, plus 512 MiB for its MariaDB |

They cost the same memory however many sites use them. Check the workers once before you switch them on: [Odroid H2 host](https://git.ochorocho.dev/ochorocho/kate-infrastructure/-/blob/main/docs/odroid.md#several-sites).

## Switch on and off

```yaml
# kate-global.yaml: once for the cluster
solr:
  version: "9.10"              # EXT:solr 13
keycloak:
  domain: auth.example.com     # a DNS record like a site's
  environment: production      # its certificate; staging while you try things out
```

```yaml
# projects/shop/kate.yaml
solr:
  enabled: true
keycloak:
  enabled: true
  realm: shop          # optional: the realm TYPO3 logs in with
```

```sh
./kate deploy shop
./kate services          # what runs, which sites use it, every core and realm with its site
```

`./kate deploy` starts a service the first time a site needs it, and updates it when `kate-global.yaml` changed (e.g. `solr.version`). It never stops one. Without `kate-global.yaml`, e.g. in CI, it keeps the settings the cluster has.

To stop using a service, set `enabled: false` in the site (or remove the block) and deploy again. The site no longer gets the variables, but its cores and realms stay; `./kate deploy` reminds you each time. `./kate remove <site>` deletes them. If the service is off or doesn't answer at that moment, they stay marked as removed (`./kate services` shows them) and are deleted as soon as it runs again, before any site can get the same core or realm name.

Remove the TYPO3 side too, or switch it off, before you switch a service off for a site. For example, EXT:solr would otherwise still try to reach Solr, and TYPO3 would still send logins to Keycloak.

To stop a service itself once no site uses it:

```sh
./kate services off solr        # or keycloak: its data stays (volume, MariaDB)
./kate services up --solr       # on again, without a site deploy
```

To drop the data for good: `kubectl delete namespace kate-services`. The next site that needs a service starts it from scratch.

## Solr

### What it needs

1. **EXT:solr in the site**, in a version that fits the cluster's Solr version (see [Solr version](#solr-version)):

   ```sh
   ./kate composer shop require apache-solr-for-typo3/solr
   ```

2. **The cores file** in the format of ddev-typo3-solr, at `.ddev/typo3-solr/config.yaml` in the site (another path: `solr.config`). Paths are relative to the site, as in DDEV:

   ```yaml
   config: "vendor/apache-solr-for-typo3/solr/Resources/Private/Solr/solr.xml"
   typo3lib: "vendor/apache-solr-for-typo3/solr/Resources/Private/Solr/typo3lib"
   configsets:
     - name: "ext_solr_13_1_0"
       path: "vendor/apache-solr-for-typo3/solr/Resources/Private/Solr/configsets/ext_solr_13_1_0"
       cores:
         - name: "shop_en"
           schema: "english/schema.xml"
         - name: "shop_de"
           schema: "german/schema.xml"
   ```

   `./kate deploy` checks the file before it builds anything: relative paths, names of letters, digits, `_` and `-`, no core twice.

### Core names are the organisation's

All sites of an organisation share one Solr, so a core name exists only once in it. The first site that creates a core owns it; another site with the same core name stops at `./kate deploy` before anything changes. Give each site's cores their own names, e.g. with the site as a prefix: `shop_en`, `blog_en` instead of `core_en`. Use the same names in DDEV, so the site configuration fits both.

### Solr version

The sites' EXT:solr version decides the Solr version, and since they share one Solr, **all sites need an EXT:solr that fits it**. kate runs `solr:9.10` unless `solr.version` in `kate-global.yaml` says otherwise, just like ddev-typo3-solr's `SOLR_BASE_IMAGE`:

| EXT:solr | TYPO3 | Solr | configset | `solr.version` |
|---|---|---|---|---|
| 13.x | 13.4 | 9.10 | `ext_solr_13_1_0` | `"9.10"` (default) |
| 14.x | 14.3 | 10.0 | `ext_solr_14_0_0` | `"10.0"` |

Source: EXT:solr's [version matrix](https://docs.typo3.org/p/apache-solr-for-typo3/solr/main/en-us/Appendix/VersionMatrix.html). A mismatch shows right after the deploy: Solr doesn't start with EXT:solr's `solr.xml`, e.g. `No module with name language-models` for EXT:solr 14 on Solr 9. Fix `solr.version` and deploy again.

To move to a new major, update every site's EXT:solr, then change `solr.version` and deploy them.

Solr runs in standalone ("user-managed") mode in either version, as in DDEV.

### What a deploy does

After the site's Helm release is rolled out, `./kate deploy` does what `ddev solrctl apply` does locally:

1. It takes `solr.xml`, `typo3lib` and every configset named in the cores file from a TYPO3 pod of the **new image**, and copies them into Solr's volume (`/var/solr/data`). Only what changed is copied: kate keeps a checksum of each in `/var/solr/data/.kate/`. Each site gets its own copy of a configset, `configsets/<namespace>_<name>`, so sites never replace each other's.

   `solr.xml` and `typo3lib` exist only once in Solr. They come from the first site that brings them and follow that site's deploys (`./kate services` shows which). A site whose files differ, because it has another EXT:solr version, gets a warning and Solr keeps what it has: **use the same EXT:solr version in every site.** When that first site has no cores left or is removed, the next site that deploys takes over.
2. **Solr restarts only for a new `solr.xml` or `typo3lib`**, which means the first deploy and EXT:solr updates. The restart takes search away from **every** site for a moment. A changed configset doesn't restart it.
3. It creates every core from the file that doesn't exist yet (`CREATE` with the configset and the schema). It reloads (`RELOAD`) the site's existing cores whose configset changed.
4. A core that still points at an older configset (e.g. `ext_solr_13_0_0` after an update to EXT:solr 13.1) is moved to the configset from the file. That needs the restart, and the core needs a reindex afterwards.

Cores that leave the file are **not deleted**. Remove them in the admin UI if you don't need them any more.

A path from the cores file that isn't in the image stops the deploy with a hint to install EXT:solr. A core Solr fails to load stops it with Solr's own error message.

### Connect TYPO3

TYPO3's containers get:

| Variable | Value |
|---|---|
| `TYPO3_SOLR_HOST` | `solr.kate-services.svc.cluster.local` |
| `TYPO3_SOLR_PORT` | `8983` |
| `TYPO3_SOLR_SCHEME` | `http` |
| `TYPO3_SOLR_PATH` | `/` |

EXT:solr reads its connection from the site configuration (`solr_*_read`, and `solr_*_write` if `solr_use_write_connection` is on). Each key can be set at the site root or per language; the language wins. Use the variables, and the core of each language:

```yaml
# config/sites/main/config.yaml
solr_enabled_read: true
solr_scheme_read: '%env(TYPO3_SOLR_SCHEME)%'
solr_host_read: '%env(TYPO3_SOLR_HOST)%'
solr_port_read: '%env(TYPO3_SOLR_PORT)%'
solr_path_read: '%env(TYPO3_SOLR_PATH)%'
languages:
  - languageId: 0
    # …
    solr_core_read: shop_en
  - languageId: 1
    # …
    solr_core_read: shop_de
```

Do the same locally: set the same variables in DDEV, then one site configuration works in both places:

```yaml
# .ddev/config.yaml
web_environment:
  - TYPO3_SOLR_SCHEME=http
  - TYPO3_SOLR_HOST=typo3-solr
  - TYPO3_SOLR_PORT=8983
  - TYPO3_SOLR_PATH=/
```

Also add the site set and the scheduler tasks EXT:solr needs, as its [documentation](https://docs.typo3.org/p/apache-solr-for-typo3/solr/main/en-us/GettingStarted/ConfigureExtension.html) describes. Then check the connection in the backend under **Search → Info**, and index under **Search → Index Queue**.

### Admin UI

Solr has no login, so it isn't exposed: a NetworkPolicy lets only the sites' TYPO3 pods reach it, and Solr itself may connect to nothing.

**The sites on one Solr have to trust each other.** Every site's TYPO3 can read, change and delete the other sites' cores, and the library in `typo3lib` is code that runs inside Solr for all of them. Core names and configsets being a site's own keeps sites from getting in each other's way by accident; it doesn't keep them apart. Sites of different owners that must not see each other's data belong in different [organisations](./organisations): each has its own Solr, which only its own sites reach. `./kate solr` opens the admin UI through a port-forward for as long as it runs:

```sh
./kate solr                                   # http://127.0.0.1:38983/solr/
./kate solr --address 192.168.178.114         # from the home network
./kate services logs solr
```

## Keycloak

### What it needs

- **Its own domain**, `keycloak.domain` in `kate-global.yaml`, with a DNS record like a site's. Keycloak gets a Gateway and a Let's Encrypt certificate for it in `kate-services` (`keycloak.environment`, `keycloak.provider`), or uses the wildcard certificate if the domain is one level below `acme.wildcard.domain`. No site can use that domain.
- **Optionally, realm files**: `*.json` exports in `.ddev/keycloak/import/` (another path: `keycloak.import`), where b13/ddev-keycloak's `ddev kcctl export` writes them. Each must be valid JSON with a realm name (`"realm"`), not `master`.

### Realm names are the organisation's

A realm belongs to the site that created it, from a realm file or as its `keycloak.realm`. Another site with the same realm name stops at `./kate deploy` before anything changes, and `./kate remove` deletes the site's realms.

### One login for all apps: the organisation's realm

The realm named like the organisation (`acme` for the organisation `acme`) is shared: every site of the organisation, and its other apps (such as Nextcloud), log in through it. A person has one account there, and with Keycloak's session one login is enough for all apps. This realm belongs to no site, so no deploy refuses it and `./kate remove` never deletes it.

```yaml
# projects/shop/kate.yaml
organisation: acme
keycloak:
  enabled: true
  import: .kate/keycloak            # acme-realm.json: "realm": "acme", the site's client and groups
  realm: acme
  access:
    "https://shop.example.com/typo3/": typo3   # client id: group
```

A realm file for it holds what the site needs: its clients, groups and roles. The first deploy creates the realm from it. Every later deploy, of any site or app, adds the parts of its file the realm doesn't have yet (Keycloak's partial import, skipping what exists). **What exists is never changed**: change it in the admin console. Realm-wide settings (`sslRequired`, login with email, …) come from the file that created the realm, so keep them the same in every app's file.

**Access by group, `keycloak.access`:** without it, every user of the realm can log in to every client. With `<client id>: <group>`, only the group's members, and those of its subgroups, get in. Everyone else sees "access denied" from Keycloak, even with a session from another app. On each deploy, `./kate deploy` makes sure of:

- a client role `access` on the client, given to the group (the group is created if missing)
- a browser flow `access-<client uuid>` for the client: the steps of Keycloak's `browser` flow (session, identity provider, form with OTP if the user set it up), then "deny access" for users without that role

People get access by joining the group in the admin console. The users, their groups and the realm's mail settings stay in the console.

### What a deploy does

- **Once, for the cluster:** Secret `keycloak` in `kate-services` with random database passwords and the admin login (`admin` and a random password), the MariaDB `keycloak-mariadb` with database and user `keycloak` (through mariadb-operator, `k8s/services/keycloak-mariadb.yaml`), the Gateway and certificate for `keycloak.domain`, and the Deployment `keycloak` with its route.
- **For each site:** every realm file whose realm doesn't exist yet is created through Keycloak's admin CLI (`kcadm.sh`). **An existing realm is never changed**, even if its file changed: change it in the admin console. The organisation's realm is the exception: missing groups, clients and roles from the file are added (see above). A new realm file is created on the next deploy, without restarting Keycloak. Then the access rules of `keycloak.access`.

Keycloak runs in production mode (`start`). Its options:

| Option | Value | Why |
|---|---|---|
| `KC_HOSTNAME` | `https://<keycloak.domain>` | the URL browsers use, and the token issuer |
| `KC_HTTP_ENABLED`, `KC_PROXY_HEADERS=xforwarded` | | TLS ends at the gateway |
| `KC_HOSTNAME_BACKCHANNEL_DYNAMIC` | `true` | server-side calls to the internal URL get internal endpoints |
| `KC_DB=mariadb` | database `keycloak` | its own MariaDB |

The first start builds Keycloak and creates its schema, which takes a minute or two. Updates of the image migrate the database on start. Only one Keycloak pod ever runs (`Recreate`), so two versions never migrate at the same time.

### Connect TYPO3

TYPO3's containers get:

| Variable | Example | For |
|---|---|---|
| `KEYCLOAK_URL` | `https://auth.example.com` | browser redirects (login, logout) |
| `KEYCLOAK_INTERNAL_URL` | `http://keycloak.kate-services.svc.cluster.local:8080` | server-side calls: discovery, token, user info, keys |
| `KEYCLOAK_REALM` | `shop` | with `keycloak.realm` only |
| `KEYCLOAK_ISSUER` | `https://auth.example.com/realms/shop` | with `keycloak.realm` only: the `iss` of every token |

Two URLs, because the public domain isn't reachable from inside the cluster by default. TYPO3 calls Keycloak on the internal URL. Keycloak still answers with the public issuer, and with internal URLs for the token and user info endpoints (dynamic backchannel), so the tokens match what the browser saw. The OpenID Connect endpoints of a realm:

```text
discovery   ${KEYCLOAK_INTERNAL_URL}/realms/<realm>/.well-known/openid-configuration
authorize   ${KEYCLOAK_URL}/realms/<realm>/protocol/openid-connect/auth      (browser)
token       ${KEYCLOAK_INTERNAL_URL}/realms/<realm>/protocol/openid-connect/token
userinfo    ${KEYCLOAK_INTERNAL_URL}/realms/<realm>/protocol/openid-connect/userinfo
logout      ${KEYCLOAK_URL}/realms/<realm>/protocol/openid-connect/logout    (browser)
```

In the realm, the TYPO3 client needs:

- **Client authentication on**, as a confidential client. Its secret goes into the site's Secret `typo3-env` (below), never into `kate.yaml`.
- **Valid redirect URIs**: the URLs of the site the extension redirects back to, e.g. `https://shop.example.com/*`.
- **Web origins**: `https://shop.example.com`.
- **SSL required:** `external requests` (Keycloak's default) or `none`. With `all requests`, Keycloak refuses the internal HTTP URL.

**Recommended extension: `b13/sso-authentication`.** Install it with `./kate composer shop require b13/sso-authentication`, then configure it with the variables above. Read its settings from `getenv()` in the site's `config/system/additional.php`, so the same code works locally with b13/ddev-keycloak.

Keep the client secret out of the repository: put it into the site's `typo3-env` Secret, which every TYPO3 container loads:

```sh
kubectl -n shop patch secret typo3-env --type merge -p '{"stringData":{"KEYCLOAK_CLIENT_SECRET":"…"}}'
kubectl -n shop rollout restart deployment/typo3-frontend deployment/typo3-backend
```

### Admin console

```sh
./kate password --keycloak      # https://auth.example.com/admin/, user admin and the password
./kate services logs keycloak   # or: mariadb
```

The admin login is the one Keycloak created on its first start. `./kate deploy` also uses it to create realms. If you change the password in the console, `./kate password` no longer knows it and deploys can't create realms: put the new password into the Secret too (`kubectl -n kate-services patch secret keycloak …` with `admin-password`, then `kubectl -n kate-services rollout restart deployment/keycloak`).

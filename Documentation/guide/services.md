# Optional services: Solr & Keycloak

A site can run two more services in its namespace, next to TYPO3:

- [**Solr**](#solr) for search with EXT:solr
- [**Keycloak**](#keycloak) as an identity provider for single sign-on

Both are **off by default** and switched per site in `projects/<site>/kate.yaml`. They take their setup from the same files as the DDEV add-ons [ddev/ddev-typo3-solr](https://github.com/ddev/ddev-typo3-solr) and [b13/ddev-keycloak](https://github.com/b13/ddev-keycloak), so a site that already uses them locally needs nothing new.

kate only runs the services and tells TYPO3 where they are through environment variables. It requires no TYPO3 extension. Connecting TYPO3 to them is the site's own configuration; the sections below show how, with the extension we recommend for each.

| | Solr | Keycloak |
|---|---|---|
| Switch | `solr.enabled: true` | `keycloak.enabled: true` |
| Needs | a cores file (`.ddev/typo3-solr/config.yaml`), EXT:solr in the site | a `domain` |
| Recommended extension | [`apache-solr-for-typo3/solr`](https://packagist.org/packages/apache-solr-for-typo3/solr) | `b13/sso-authentication` |
| Reachable at | inside the cluster only, `http://typo3-solr:8983/` | `https://<domain>/auth/` |
| Data | its own volume (`data-typo3-solr-0`, 2 GiB, node-local) | database `keycloak` in the site's MariaDB |
| Admin | `./kate solr <site>` | `https://<domain>/auth/admin/`, login from `./kate password <site> --keycloak` |
| Memory | 768 MiB requested, 1 GiB limit | 512 MiB requested, 1 GiB limit |

Each one needs about 0.75 GiB more on the workers. Before you switch them on for several sites, check the memory: [Odroid H2 host](https://git.ochorocho.dev/ochorocho/kate-infrastructure/-/blob/main/docs/odroid.md#several-sites).

## Switch on and off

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
```

To switch off, set `enabled: false` (or remove the block) and deploy again. The service's pods, Service, route and NetworkPolicy go away and TYPO3 no longer gets its variables, but **the data stays**: Solr's volume and Keycloak's database. Switched on again, both are there as before. `./kate deploy` reminds you of the kept data each time. To drop it:

```sh
# Solr's index and configsets
kubectl -n shop delete pvc data-typo3-solr-0

# Keycloak's database (the objects have cleanupPolicy Skip, so the database
# itself is dropped by hand)
kubectl -n shop delete grant/keycloak user/keycloak database/keycloak
kubectl -n shop exec -i typo3-mariadb-0 -c mariadb -- \
  mariadb -uroot -p"$(kubectl -n shop get secret typo3-mariadb -o jsonpath='{.data.root-password}' | base64 -d)" \
  -e 'DROP DATABASE keycloak'
```

`./kate remove <site>` deletes the namespace, and with it both.

Remove the TYPO3 side too, or switch it off, before you switch a service off. For example, EXT:solr would otherwise still try to reach Solr, and TYPO3 would still send logins to Keycloak.

## Solr

### What it needs

1. **EXT:solr in the site**, in a version that fits the Solr version (see [Solr version](#solr-version)):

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
         - name: "core_en"
           schema: "english/schema.xml"
         - name: "core_de"
           schema: "german/schema.xml"
   ```

   `./kate deploy` checks the file before it builds anything: relative paths, names of letters, digits, `_` and `-`, no core twice.

### Solr version

The site's EXT:solr version decides the Solr version. kate runs `solr:9.10` unless `solr.version` says otherwise, just like ddev-typo3-solr's `SOLR_BASE_IMAGE`:

| EXT:solr | TYPO3 | Solr | configset | `solr.version` |
|---|---|---|---|---|
| 13.x | 13.4 | 9.10 | `ext_solr_13_1_0` | `"9.10"` (default) |
| 14.x | 14.3 | 10.0 | `ext_solr_14_0_0` | `"10.0"` |

Source: EXT:solr's [version matrix](https://docs.typo3.org/p/apache-solr-for-typo3/solr/main/en-us/Appendix/VersionMatrix.html). A mismatch shows right after the first deploy: Solr doesn't start with EXT:solr's `solr.xml`, e.g. `No module with name language-models` for EXT:solr 14 on Solr 9. Fix `solr.version` and deploy again.

```yaml
solr:
  enabled: true
  version: "10.0"      # EXT:solr 14
```

Solr runs in standalone ("user-managed") mode in either version, as in DDEV.

### What a deploy does

After the Helm release is rolled out, `./kate deploy` does what `ddev solrctl apply` does locally:

1. It takes `solr.xml`, `typo3lib` and every configset named in the cores file from a TYPO3 pod of the **new image**, and copies them into Solr's volume (`/var/solr/data`). Only what changed is copied: kate keeps a checksum of each in `/var/solr/data/.kate/`.
2. **Solr restarts only for a new `solr.xml` or `typo3lib`**, which means the first deploy and EXT:solr updates. A changed configset doesn't restart it.
3. It creates every core from the file that doesn't exist yet (`CREATE` with the configset and the schema). It reloads (`RELOAD`) the existing cores whose configset changed.
4. A core that still points at an older configset (e.g. `ext_solr_13_0_0` after an update to EXT:solr 13.1) is moved to the configset from the file. That needs the restart, and the core needs a reindex afterwards.

Cores and configsets that leave the file are **not deleted**. Remove them in the admin UI if you don't need them any more.

A path from the cores file that isn't in the image stops the deploy with a hint to install EXT:solr. A core Solr fails to load stops it with Solr's own error message.

### Connect TYPO3

TYPO3's containers get:

| Variable | Value |
|---|---|
| `TYPO3_SOLR_HOST` | `typo3-solr` |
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
    solr_core_read: core_en
  - languageId: 1
    # …
    solr_core_read: core_de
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

Solr has no login, so it isn't exposed: a NetworkPolicy lets only the site's TYPO3 pods reach it. `./kate solr` opens the admin UI through a port-forward for as long as it runs, on a port that stays the same for each site:

```sh
./kate solr shop                              # http://127.0.0.1:38xxx/solr/
./kate solr shop --address 192.168.178.114    # from the home network
./kate logs shop solr
```

## Keycloak

### What it needs

- **A domain.** Keycloak answers under `https://<domain>/auth/`, through the site's own Gateway and certificate. No extra DNS record or certificate is needed.
- **Optionally, realm files**: `*.json` exports in `.ddev/keycloak/import/` (another path: `keycloak.import`), where b13/ddev-keycloak's `ddev kcctl export` writes them. They must be valid JSON and together at most 900 KiB, the size of one ConfigMap.

::: warning /auth belongs to Keycloak
With Keycloak on, the site's route sends `/auth` and everything below it to Keycloak. A TYPO3 page with the slug `/auth` is then unreachable. `/authors` and other slugs that only start with "auth" stay with TYPO3: the route matches whole path segments.
:::

### What a deploy does

- **Once:** Secret `typo3-keycloak` with a random database password and the admin login (`admin` and a random password). It is created for every site, so Keycloak can be switched on any time.
- **With `keycloak.enabled`:**
  - database `keycloak` and user `keycloak` in the site's MariaDB, through mariadb-operator (`k8s/platform/optional/keycloak.yaml`)
  - ConfigMap `keycloak-import` from the realm files
  - Deployment `typo3-keycloak` and its route rule

Keycloak runs in production mode (`start`). Its options:

| Option | Value | Why |
|---|---|---|
| `KC_HOSTNAME` | `https://<domain>/auth` | the URL browsers use, and the token issuer |
| `KC_HTTP_RELATIVE_PATH` | `/auth` | everything under `/auth`, like the route |
| `KC_HTTP_ENABLED`, `KC_PROXY_HEADERS=xforwarded` | | TLS ends at the gateway |
| `KC_HOSTNAME_BACKCHANNEL_DYNAMIC` | `true` | server-side calls to the internal URL get internal endpoints |
| `KC_DB=mariadb` | database `keycloak` | the site's MariaDB |

The first start builds Keycloak and creates its schema, which takes a minute or two. Updates of the image migrate the database on start. Only one Keycloak pod ever runs (`Recreate`), so two versions never migrate at the same time.

**Realm import:** Keycloak imports the realm files on every start and **skips realms that already exist**. A changed file does not update a realm that exists already, and doesn't restart Keycloak by itself. Change existing realms in the admin console. To bring in a new realm file, deploy and then restart Keycloak:

```sh
./kate deploy shop
kubectl -n shop rollout restart deployment/typo3-keycloak
```

### Connect TYPO3

TYPO3's containers get:

| Variable | Example | For |
|---|---|---|
| `KEYCLOAK_URL` | `https://shop.example.com/auth` | browser redirects (login, logout) |
| `KEYCLOAK_INTERNAL_URL` | `http://typo3-keycloak:8080/auth` | server-side calls: discovery, token, user info, keys |
| `KEYCLOAK_REALM` | `shop` | with `keycloak.realm` only |
| `KEYCLOAK_ISSUER` | `https://shop.example.com/auth/realms/shop` | with `keycloak.realm` only: the `iss` of every token |

Two URLs, because the site's domain isn't reachable from inside the cluster by default. TYPO3 calls Keycloak on the internal URL. Keycloak still answers with the public issuer, and with internal URLs for the token and user info endpoints (dynamic backchannel), so the tokens match what the browser saw. The OpenID Connect endpoints of a realm:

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
./kate password shop --keycloak      # https://shop.example.com/auth/admin/, user admin and the password
./kate logs shop keycloak
```

The admin login is the one Keycloak created on its first start. If you change the password in the console, `./kate password` no longer knows it.

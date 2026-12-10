# Organisations

An organisation is a group of sites that belong together and the services they share. Its Solr and Keycloak are for its own sites; no site of another organisation reaches them, and its deploy credentials reach nothing outside it.

```text
organisation acme
├── apps       acme-shop, acme-blog     each in its own namespace, with its own database, Valkey and Garage
└── services   Solr, Keycloak           in the namespace org-acme, for acme's apps only
```

Use one organisation per owner: a company, a customer, a team. Sites inside one organisation trust each other, see [Shared services](./services#admin-ui).

## Put a site into an organisation

```yaml
# projects/shop/kate.yaml
organisation: acme
```

That is all a site needs; `./kate new` asks for it (or `--org acme`). A site without `organisation:` is in the organisation `default`, whose services live in the namespace `kate-services`, so a cluster without organisations works as before.

`./kate deploy` labels the site's namespace with its organisation (`typo3-kate/organisation=acme`). The organisation's services get the namespace `org-acme`; no site can use a namespace that starts with `org-`.

## See which namespaces belong together

Kubernetes has no idea of an organisation: it is that label on several namespaces. `./kate org` lists them:

```text
Organisation  Namespace        Holds                                       Labels
acme          org-acme         services: keycloak 1/1, solr 1/1, …         ok
acme          acme-shop        site shop                                   ok
acme          -                site blog, not deployed                     -
default       kate-services    services: none yet                          -
default       old-site         site old-site                               no organisation label: ./kate deploy old-site
```

A site whose namespace has no organisation label can't reach its organisation's services yet: deploy it once.

In [Headlamp](./dashboard#organisations-as-projects) each organisation is a **project** (**Projects** in the sidebar, or `/project/<organisation>`): its namespaces carry `headlamp.dev/project-id=<organisation>` too, so the project shows the organisation's sites and services together, with its own map. Namespaces deployed before that label existed get it with their next deploy, or at once from `./kate org`, which offers to add it.

The settings of an organisation's services are in `kate-global.yaml`:

```yaml
# kate-global.yaml
organisations:
  acme:
    solr:
      version: "10.0"
    keycloak:
      domain: auth.acme.example     # every organisation's Keycloak needs its own domain
      environment: production
```

For `default` they stay at the top level (`solr:`, `keycloak:`), as described in [Shared services](./services#switch-on-and-off).

```sh
./kate status                       # every site with its organisation
./kate services                     # every organisation's services, their sites, cores and realms
./kate services --org acme up --solr
./kate solr --org acme              # that Solr's admin UI
./kate password --keycloak --org acme
```

Without `--org` these commands use the only organisation there is, or ask which one. A name that neither the cluster nor this checkout knows is taken for a typo: only `./kate services up` and `./kate org` start a new organisation, after asking on a terminal.

### Move a site

Change `organisation:` and deploy. That only works while the site has no Solr cores and no Keycloak realms in its old organisation: they would stay behind. Switch both off for the site and remove it (`./kate remove`), or keep the organisation.

Core and realm names are unique within an organisation, so `acme` and another organisation can both have a core `core_en`. One realm is shared instead: the one named like the organisation, through which all its sites and apps can log in with one account, see [One login for all apps](./services#one-login-for-all-apps-the-organisation-s-realm).

### What it costs

Each organisation that uses both services runs its own Solr, Keycloak and Keycloak database: about 1.8 GiB of memory requests. A service only starts when a site of the organisation switches it on.

## Deploy credentials for one organisation

By default every pipeline deploys with the cluster admin's kubeconfig and could read any site's Secrets. An organisation's own kubeconfig works in that organisation's namespaces and nowhere else:

```sh
./kate org kubeconfig acme --output kubeconfig-acme   # as the cluster admin; the file is readable by you only
```

Without `--output`, a terminal asks for the file name; the kubeconfig holds a token and is never printed onto a terminal. Redirected (`> file`) it goes to stdout.

Give the file to the organisation's pipelines as `KUBECONFIG` ([Deploy from GitLab CI](./gitlab-ci)). `./kate` then deploys, removes and inspects that organisation's sites as usual. To replace the token, e.g. after it leaked, run `./kate org kubeconfig acme --rotate`: the old file stops working.

The command creates what the credentials need, once for the cluster and once for the organisation (`k8s/organisations/deployer.yaml`):

- a ServiceAccount `deployer` in the organisation's services namespace, with a token
- inside a namespace it can do everything `./kate` needs, but only through a binding it creates for itself there
- in those namespaces it can also give an app's own ServiceAccounts Roles (charts such as openDesk's bring Roles for leader election and bootstrap jobs); Kubernetes lets it grant only rights it holds there itself
- two admission policies limit its cluster-wide rights: it creates, changes and deletes only namespaces labelled with its organisation, and binds only itself, or a Role to ServiceAccounts of the same namespace, only in those

What such credentials can't do:

| Blocked | Because |
|---|---|
| read Secrets, exec into pods or change anything in another organisation's namespaces | no binding there, and none can be created |
| take over another organisation's namespace by relabelling it | the admission policy checks the label before and after |
| put its namespace into another organisation's Headlamp project | the admission policy allows only its own organisation in `headlamp.dev/project-id` |
| run a privileged pod | every namespace of an organisation enforces the `baseline` pod security level |
| create a services namespace (`org-…`) | they hold the deployers' tokens; the cluster admin creates them |
| give anyone more rights than it has | its Roles pass Kubernetes' escalation check (it has no `escalate` or `bind` on Roles); it binds no ClusterRole but its own, and no user, group or ServiceAccount of another namespace |
| bind an app's Role in a services namespace | they hold the deployers' tokens |

### What stays with the cluster admin

With an organisation's credentials, `./kate` leaves to the admin what reaches beyond the organisation, and says so instead of failing halfway:

| Task | With an organisation's credentials |
|---|---|
| an existing site joins the organisation | the admin deploys it once with `organisation:` set; after that the organisation's credentials can |
| the wildcard certificate (`acme.wildcard`) | must exist already; the site only gets its permission to use it |
| the in-cluster DNS rule of a site with imgproxy | the admin deploys that site once |
| `./kate remove --delete-volumes` | refused; the NFS volumes stay as `Released`, and the admin deletes them |
| `./kate dns`, `./kate org kubeconfig` | admin only (`./kate org` lists the organisation's own namespaces) |

### Limits

The credentials separate the organisations' namespaces and data. They don't cover everything:

- **Host names.** An organisation can request a certificate and a route for a host name that belongs to another. `./kate deploy` refuses a domain that is taken, but someone using `kubectl` directly with the credentials is not stopped.
- **What everyone can read.** The names of all namespaces with their site and domain, the nodes, and the list of volumes.
- **The wildcard certificate's permissions.** An organisation can create and delete any site's permission to use it, not only its own.
- **The registry.** It has no login, so every organisation can pull every site's image.

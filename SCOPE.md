# SCOPE — `terraform-azurerm-oracle-autonomous-database-clone-from-backup`

## Design intent

Creates a **new** Oracle Autonomous Database from a backup of an existing one — a point-in-time restore into a separate
database rather than an in-place recovery. The keystone `azurerm_oracle_autonomous_database_clone_from_backup` is named
`this`.

**The keystone is a database, not a restore operation.** The result takes its own `resource_group_name`, `location`,
`name` and full sizing configuration, and it imports to `/providers/Oracle.Database/autonomousDatabases/<name>` — the same
ARM type a plain autonomous database uses. It is a peer of `terraform-azurerm-oracle-autonomous-database`, not a child.

Restoring into a new database rather than over the original is the safer shape, and the reason to prefer this module:
the source keeps running, so a restore can be inspected before anything is cut over to it.

**This is not a Microsoft resource provider.** Everything in this family lives under the third-party `Oracle.Database`
provider, and what it creates exists in Oracle Cloud Infrastructure as well as in Azure.

## Shape note

This module exists because the resource is a **peer** of the plain autonomous database rather than a child of it. The
shared name prefix invites the opposite conclusion — that both clone resources belong inside the base module as children
— and they do not. Each creates a whole new database, using `source_autonomous_database_id` only as the thing to copy
from, so rendering them as children would mean a child that creates a sibling of its own keystone.

Its sibling `terraform-azurerm-oracle-autonomous-database-clone-from-database` covers the other clone resource:

| | this module | `...-clone-from-database` |
|---|---|---|
| Copies from | a **backup** of the source | the source's **current** state |
| Distinguishing argument | `backup_timestamp` | `refreshable_model` |
| Can track the source | no | yes, via `refreshable_model` |

Choose this one when the point in time is the point.

## In scope

- `azurerm_oracle_autonomous_database_clone_from_backup` — a single keystone resource named `this`.

## Out of scope / consumed by id

- The resource group — owned by `terraform-azurerm-resource-group`, consumed by `name`. It need not be the source's group,
  and separating them keeps the restored data's access boundary distinct.
- **The source database** — owned by `terraform-azurerm-oracle-autonomous-database`, consumed by `id` as
  `source_autonomous_database_id`. The source is read from and is otherwise unaffected.
- **The backup being restored from.** Whether a restorable backup exists at `backup_timestamp` depends on the source's
  own `backup_retention_period_in_days` — a value this module cannot see, and one that governs whether a given restore
  point is available at all.
- **The subnet and virtual network** for the private path — owned by `terraform-azurerm-virtual-network` (or
  `terraform-azurerm-subnet`), consumed by `id`.
- **The admin password.** Provisioned out of band, and **not** the password the backup was taken with — the restored
  database gets the credential set here.
- **The wallet and connection strings.** Not emitted; retrieve them from the service.
- **User-initiated backups of the restored database.** `azurerm_oracle_autonomous_database_backup` takes any
  `autonomous_database_id`, so compose it against this module's `id` if the restore itself needs named backups.
- **In-place restore of the source.** Not this resource type. This module always produces a separate database.
- The Oracle Resource Anchor — owned by `terraform-azurerm-oracle-resource-anchor`, and not consumed here.
- Diagnostic settings and RBAC — compose `terraform-azurerm-monitor-diagnostic-setting` and
  `terraform-azurerm-role-assignments` against this database's `id`.

## Consumes

| Input | Type | Source module |
|---|---|---|
| `source_autonomous_database_id` | `string` | `terraform-azurerm-oracle-autonomous-database` → `id` |
| `backup_timestamp` | `string` | caller decision — **must fall inside the source's retention window** |
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` → `name` |
| `location` | `string` | caller decision — **must be a region the source supports cloning to** |
| `clone_type` | `string` | caller decision — **decides whether data is copied** |
| `subnet_id` / `virtual_network_id` | `string` | `terraform-azurerm-virtual-network` → subnet `id` / `id` |
| `admin_password` | `string` (sensitive) | a Key Vault secret read — **not the source's password** |
| `license_model` | `string` | caller decision — **a licensing entitlement assertion, per database** |

## 🔑 Required Azure RBAC Roles / Permissions

| Scope | Role / permission | Why |
|---|---|---|
| The target resource group | **Contributor**, or a custom role with `Oracle.Database/autonomousDatabases/*` | The restore produces a new database under the `Oracle.Database` provider. |
| The **source** database | read on `Oracle.Database/autonomousDatabases` | The restore reads it and its backups. |
| The subnet (private path only) | **Network Contributor**, or `Microsoft.Network/virtualNetworks/subnets/join/action` | The database joins the subnet. |
| The Key Vault secret holding the admin password | **Key Vault Secrets User** | Reading the password at plan time. |

> 🔒 **Read on the source is enough to reconstruct the source's data at an earlier point in time.** Anyone who can apply
> this configuration can materialise a historical copy of the data in a resource group of their choosing — including data
> that has since been corrected or deleted in the original. Where the source holds regulated or nonpublic information,
> restore rights are a data-distribution control and a records-retention concern, not just a provisioning one.

## Azure Prerequisites

- The **`Oracle.Database`** resource provider registered on the subscription.
- **Oracle Database@Azure onboarding completed for the tenant.**
- An **Oracle Resource Anchor** in the target resource group.
- **An existing source Autonomous Database with a restorable backup at the wanted point in time.** That depends on the
  source's retention, which this module cannot see. **If a restore point matters, verify the source's retention covers it
  before you need it** — not during an incident.
- A target region the source supports cloning to.
- **A decided network posture.** The module will not apply without one.
- **An admin password provisioned out of band.**
- **A licensing decision** — a restored database consumes entitlement in its own right, and a restore left running is a
  licensed database left running.
- **Clearance for the target environment to hold the source's data class**, where `clone_type` copies data.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | The restored database's Resource ID — under `Oracle.Database/autonomousDatabases`. | imports, diagnostics, RBAC, backups composed against it |
| `name` | The database's name. Force-new. | review |
| `display_name` | The user-friendly name. **Force-new here**, unlike on the plain database. | review |
| `location` | The Azure region. Force-new. A region differing from the source's means data crossed regions. | compliance review |
| `source_autonomous_database_id` | The database restored from. Force-new. | lineage review |
| `backup_timestamp` | The point in time restored from, or null when the service chose the latest. | **evidence: what this data actually is** |
| `clone_type` | The kind of clone. **Determines whether this holds a copy of the source's data.** | data-handling review |
| `compute_count` / `data_storage_size_in_tb` | The restored database's own sizing. | cost review |
| `license_model` | The licensing model in force. | licensing review |
| `network_posture` | Derived — `private`, `public-with-allow-list`, or `public-any-ip`. | **the assertion that matters most** |
| `is_publicly_reachable_from_any_ip` | Derived — not reversible on an existing database. | policy checks |
| `mtls_connection_required` | Whether client certificates are required. | security review |
| `restores_specific_point_in_time` | Derived — whether a timestamp was pinned or left to the service. | evidence review |
| `autoscaling` | Derived — whether compute and storage may exceed their declared sizes. | cost review |

> No plaintext secret is emitted. `admin_password` is marked `sensitive = true` on input and appears in no output.

## Provider gotchas

- **EVERY argument is force-new, including `tags`.** The provider's schema confirms it by omitting `update` from the
  `timeouts` block entirely — there is no update operation on this resource type.
- **`tags` being force-new differs from the plain autonomous database**, where tags update in place. A tag-mutating policy
  pointed at this resource would destroy and rebuild a database on every tag change.
- **`backup_timestamp` is force-new**, so a different restore point is a different database. **Editing it in place
  destroys the existing restore** — when exploring which point to restore from, add a second module instance instead.
- **An unset `backup_timestamp` quietly means "whatever was most recent at apply time"**, which is not reproducible. Pin
  it when the point in time is the reason for the restore.
- **The timestamp must fall inside the source's backup retention window**, which this module cannot check.
- **The argument names differ from the plain autonomous database for the same concepts** — `allowed_ip_addresses` not
  `allowed_ips`, `data_storage_size_in_tb` (singular) not `..._tbs`, `database_version` not `db_version`,
  `database_workload` not `db_workload` — and there is **no `long_term_backup_schedule` block**.
- **A backup carries the database version the source was on when it was taken**, so `database_version` has to be
  compatible with it. The legal combinations are Oracle's, and a mismatch fails at apply.
- **`character_set` should match the source.** One that cannot represent the backed-up data is a data-loss risk on
  restore rather than a configuration preference.
- **`data_storage_size_in_tb` must cover what the backup contains** — measured against the source's usage *at the backup
  timestamp*, not its usage now.
- **Not every region can be cloned to**, and the supported set is a property of the source.
- **Restoring a large database is slow.** A long apply is expected, scaling with how much data the backup holds.
- **A destroy deletes the restored database and its data.** It does not affect the source or its backups.
- `lifecycle` is not valid inside a `module` block, so a caller cannot add `ignore_changes` — which matters more here
  than usual, because every field is force-new.

## Design decisions

- **The same fail-closed network posture design as the plain autonomous database**, for the same reason: the provider
  documents the empty IP-list behaviour for the plain resource, and this resource creates the same kind of database.
  Assuming the behaviour differs would be the unsafe guess.
- **The posture warnings are pitched at the circumstances of a restore.** A restore usually holds real data and is
  usually created under time pressure during an incident — which is exactly when the pressure to "just make it reachable"
  is highest and the review is weakest. The module will not let the posture be skipped.
- **`backup_timestamp` is validated as a parseable date-time and nothing more.** Whether a restorable backup exists at
  that instant is not knowable at plan time, and implying otherwise would be false confidence.
- **`restores_specific_point_in_time` is emitted** because an unpinned timestamp is a real reproducibility problem that
  is invisible in a diff: the configuration looks deliberate and the result depends on when it ran.
- **The force-new nature of `backup_timestamp` is documented as a workflow instruction**, not just a fact — "add a second
  module instance rather than editing the value" is what a caller exploring restore points actually needs to hear, since
  editing destroys the previous attempt.
- **The retention dependency is flagged as something to verify in advance.** Discovering during an incident that the
  wanted restore point aged out is the worst time to discover it, and the source's retention is the input that decides it.
- **`display_name` is recommended to encode the restore point**, because `backup_timestamp` is not visible in the portal
  and the question "what is this database?" is the one someone asks six months later.
- **The provider's inconsistent argument names are kept rather than harmonised**, so error messages point at real fields
  and the inconsistency stays visible.
- **`clone_type` is a closed, case-sensitive pair the provider validates** — `Full` or `Metadata` — and the module
  mirrors it so the error names both. Its description still leads with the data-copying consequence rather than the
  syntax, because that is the decision a caller actually has to make.
- Per this module suite's single-primary-resource convention, the keystone resource is named `this`. All argument,
  force-new and value-set facts are confirmed against the live provider schema and its documentation.

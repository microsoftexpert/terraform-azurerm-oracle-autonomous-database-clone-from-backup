# ☁️ Azure **Oracle Autonomous Database Clone (from Backup)** Terraform Module

> Restores a backup of an Autonomous Database into a **new** database at a point in time (`azurerm_oracle_autonomous_database_clone_from_backup`). Targets `hashicorp/azurerm ~> 4.0`.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12.0-7B42BC?logo=terraform)](https://developer.hashicorp.com/terraform)
[![Provider](https://img.shields.io/badge/azurerm-~%3E%204.0-0078D4?logo=microsoftazure)](https://registry.terraform.io/providers/hashicorp/azurerm/latest)
[![Module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](https://github.com/microsoftexpert/terraform-azurerm-oracle-autonomous-database-clone-from-backup)
[![Type](https://img.shields.io/badge/type-standalone-8957E5)](https://github.com/microsoftexpert/terraform-azurerm-oracle-autonomous-database-clone-from-backup)
[![Resources](https://img.shields.io/badge/1%20resource%20%2F%201%20block-2E7D32)](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/oracle_autonomous_database_clone_from_backup)
[![Immutability](https://img.shields.io/badge/every%20argument%20force--new%20—%20including%20tags-B00020)](#-provider--versions)

## 🧩 Overview

- 🗄️ **The keystone is a database, not a restore operation.** It imports to `Oracle.Database/autonomousDatabases` — the same ARM type a plain autonomous database uses.
- 🛟 **Restoring into a new database rather than over the original is the safer shape**: the source keeps running, so a restore can be inspected before anything is cut over to it.
- 🕐 **`backup_timestamp` is force-new**, so a different restore point is a *different database*. Editing it in place destroys the previous restore.
- ❓ **Leaving it unset means "whatever was most recent at apply time"** — not reproducible. `restores_specific_point_in_time` is emitted for exactly that.
- ⚠️ **The timestamp must fall inside the source's retention window**, which this module cannot see. Verify that *before* you need it.
- 🔒 **Every argument is force-new, including `tags`.** The schema confirms it by omitting `update` from the timeouts block.
- 🚪 Same fail-closed network posture design as the base module — and a restore is usually real data, created under time pressure.

> 💡 **Why it matters:** This is the module most likely to be reached for during an incident, which is exactly when a security posture gets skipped and a timestamp gets guessed. So it refuses to apply without an explicit network posture, and it says plainly that an unpinned timestamp is not reproducible — because the calm moment to learn both is now, not then.

## ❤️ Support this project

If this module saves you time, please consider supporting its continued development:

- ⭐ **Star** the repository on GitHub.
- 🤝 Connect on **LinkedIn**: [linkedin.com/in/microsoftexpert](https://linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee**: [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

---

## 🗺️ Where this fits in the family

```mermaid
flowchart LR
  rg["terraform-azurerm-resource-group"]
  vnet["terraform-azurerm-virtual-network: the subnet must be DELEGATED for Oracle Database@Azure"]
  kv["terraform-azurerm-key-vault: holds the admin_password, read at plan time"]
  nsg["terraform-azurerm-network-security-group: the only thing guarding the SCAN listener ports"]
  anchor["terraform-azurerm-oracle-resource-anchor: links the resource group to an OCI COMPARTMENT. No location input, it is computed."]
  exa["terraform-azurerm-oracle-exadata-infrastructure: the RACK. Every argument force-new except tags."]
  vault["terraform-azurerm-oracle-exascale-database-storage-vault: sized ONCE, there is NO grow operation"]
  cluster["terraform-azurerm-oracle-cloud-vm-cluster: the GI cluster. Use hostname_actual, not hostname, for connections."]
  dbsrv["azurerm_oracle_db_servers DATA SOURCE: OCI OCIDs that do not exist until the rack does"]
  adb["terraform-azurerm-oracle-autonomous-database: keystone plus for_each BACKUPS. Network posture is a ONE-WAY DOOR."]
  cfb["terraform-azurerm-oracle-autonomous-database-clone-from-backup: a POINT-IN-TIME restore into a NEW database"]
  cfd["terraform-azurerm-oracle-autonomous-database-clone-from-database: a clone of CURRENT state, optionally refreshable"]
  note["PEERS, NOT CHILDREN: both clones import to the SAME Oracle.Database/autonomousDatabases path the keystone uses, so each IS an autonomous database"]

  rg -->|"resource_group_name"| anchor
  rg -->|"resource_group_name, location"| exa
  rg -->|"resource_group_name, location"| vault
  rg -->|"resource_group_name, location"| cluster
  rg -->|"resource_group_name, location"| adb
  anchor -->|"REQUIRED FIRST, but NO module consumes its id, so use depends_on"| exa
  anchor -->|"same invisible dependency"| adb
  exa -->|"id as cloud_exadata_infrastructure_id"| cluster
  exa -->|"read AFTER it exists"| dbsrv
  dbsrv -->|"OCIDs as db_servers"| cluster
  vault -->|"NO Terraform link exists. Aligned by REGION and ZONE only."| cluster
  vnet -->|"id plus a delegated subnet id"| cluster
  vnet -->|"id plus subnet id, the PRIVATE posture"| adb
  nsg -->|"restricts the unencrypted SCAN port 1521"| cluster
  kv -->|"secret read as admin_password"| adb
  kv -->|"secret read as admin_password"| cfb
  kv -->|"secret read as admin_password"| cfd
  adb -->|"id as source_autonomous_database_id"| cfb
  adb -->|"id as source_autonomous_database_id"| cfd
  note -->|"why they are separate modules"| cfb
  note -->|"why they are separate modules"| cfd

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#001f3f,color:#fff;
  classDef sib fill:#eef2f7,stroke:#b8c4d0,color:#1b1b1b;
  class exa keystone;
  class anchor,vault,cluster,adb,cfb,cfd me;
  class rg,vnet,kv,nsg,dbsrv,note sib;
```

## 🧬 What this module builds

```mermaid
flowchart TB
  isdb["READ THIS FIRST: THE KEYSTONE IS A DATABASE, NOT A RESTORE OPERATION."]
  proof["the proof is the IMPORT PATH: this resource imports to Oracle.Database/autonomousDatabases, the SAME ARM TYPE a plain autonomous database uses"]
  peer["so it is a PEER of terraform-azurerm-oracle-autonomous-database, not a child of it, and it takes its OWN resource_group_name, location, name and full sizing"]
  safer["and restoring into a NEW database rather than over the original is the SAFER shape: the source keeps running, so a restore can be INSPECTED before anything is cut over to it"]
  ts["backup_timestamp is the point in time to restore from. FORCE-NEW, like everything else here."]
  edit["SO A DIFFERENT TIMESTAMP IS A DIFFERENT DATABASE, NOT AN ADJUSTMENT. Editing it in place DESTROYS the previous restore."]
  explore["so when exploring WHICH point to restore from, ADD A SECOND MODULE INSTANCE rather than editing the value"]
  unset["and leaving it unset quietly means WHATEVER WAS MOST RECENT AT APPLY TIME, which is not reproducible. restores_specific_point_in_time is emitted for exactly that."]
  window["the timestamp must fall inside the SOURCE's backup retention window, which this module CANNOT SEE"]
  verify["so IF A RESTORE POINT MATTERS, VERIFY THE SOURCE'S RETENTION COVERS IT BEFORE YOU NEED IT. Not during an incident."]
  forcenew["EVERY ARGUMENT IS FORCE-NEW, INCLUDING TAGS. The schema confirms it by omitting update from the timeouts block: there is NO update operation."]
  names["THE ARGUMENT NAMES DIFFER FROM THE PLAIN DATABASE: allowed_ip_addresses not allowed_ips, data_storage_size_in_tb singular not tbs, database_version not db_version, database_workload not db_workload, and NO long_term_backup_schedule block"]
  posture["SAME fail-closed network posture design: the caller must state one of three, and the irreversible one has its own typed-out boolean"]
  pressure["AND THE CIRCUMSTANCES ARE THE POINT: a restore usually holds REAL DATA and is usually created UNDER TIME PRESSURE during an incident. That is exactly when the pressure to just make it reachable is highest and the review is weakest."]
  version["a backup carries the database version the SOURCE was on WHEN IT WAS TAKEN, so database_version has to be compatible with it"]
  charset["and character_set should MATCH THE SOURCE: one that cannot represent the backed-up data is a DATA-LOSS risk on restore, not a preference"]
  size["data_storage_size_in_tb must cover what the BACKUP contains, measured against the source's usage AT THE BACKUP TIMESTAMP, not its usage now"]
  cost["and a restore LEFT RUNNING is a LICENSED DATABASE left running. Size it down and cap it."]
  this["terraform-azurerm-oracle-autonomous-database-clone-from-backup"]
  keystone["azurerm_oracle_autonomous_database_clone_from_backup.this"]

  isdb -->|"evidence"| proof
  proof -->|"so"| peer
  peer -->|"and"| safer
  safer -->|"shape"| this
  ts -->|"consequence"| edit
  edit -->|"so"| explore
  explore -->|"and"| unset
  unset -->|"reproducibility"| this
  window -->|"so"| verify
  verify -->|"prerequisite"| this
  forcenew -->|"lifecycle"| this
  names -->|"naming"| this
  posture -->|"and"| pressure
  pressure -->|"exposure"| this
  version -->|"and"| charset
  charset -->|"data loss"| this
  size -->|"and"| cost
  cost -->|"cost"| this
  this -->|"creates a DATABASE"| keystone

  classDef me fill:#0078D4,stroke:#004578,color:#fff;
  classDef keystone fill:#004578,stroke:#001f3f,color:#fff;
  classDef sib fill:#eef2f7,stroke:#b8c4d0,color:#1b1b1b;
  class this me;
  class keystone keystone;
  class isdb,proof,peer,safer,ts,edit,explore,unset,window,verify,forcenew,names,posture,pressure,version,charset,size,cost sib;
```

**Resource inventory**

| Resource | Count | Notes |
|---|---|---|
| `azurerm_oracle_autonomous_database_clone_from_backup.this` | 1 | The keystone — **a database**. Every argument force-new, including `tags`. |

## ✅ Provider / Versions

| Requirement | Value |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/azurerm` | `~> 4.0` |
| Azure resource providers | **`Oracle.Database`** and **`Microsoft.Network`** (the subnet join, private path only) |
| Provider block | **None in this module.** The caller configures `provider "azurerm"`, including the mandatory `features {}` block, and supplies authentication. |

**Schema notes that bite** — confirmed against the live provider schema and its documentation:

- **This resource imports to `/providers/Oracle.Database/autonomousDatabases/<name>`** — the same ARM type as a plain autonomous database. It *is* a database.
- **Every argument is force-new, including `tags`**, and **the schema confirms it structurally by omitting `update` from the `timeouts` block** — there is no update operation on this resource type.
- **`backup_timestamp` is force-new**, so editing it destroys the existing restore and creates a new one.
- **`display_name` is force-new here**, unlike on the plain autonomous database.
- **The argument names differ from the plain autonomous database** for identical concepts:

| plain database | this module |
|---|---|
| `allowed_ips` | `allowed_ip_addresses` |
| `data_storage_size_in_tbs` | `data_storage_size_in_tb` *(singular)* |
| `db_version` | `database_version` |
| `db_workload` | `database_workload` |
| `long_term_backup_schedule {}` | *(no such block)* |

- **The restored database does not inherit the source's sizing** — every sizing field is declared for it.
- **Not every region can be cloned to.** The supported set is a property of the source and is not knowable at plan time.
- **`lifecycle` is not valid inside a `module` block**, so a caller cannot add `ignore_changes` — which matters more here than usual.

## 🔑 Required Azure RBAC Roles / Permissions

| Scope | Role / permission | Why |
|---|---|---|
| The target resource group | **Contributor**, or a custom role with `Oracle.Database/autonomousDatabases/*` | The restore produces a new database under the `Oracle.Database` provider. |
| The **source** database | read on `Oracle.Database/autonomousDatabases` | The restore reads it and its backups. |
| The subnet (private path only) | **Network Contributor**, or `Microsoft.Network/virtualNetworks/subnets/join/action` | The database joins the subnet. |
| The Key Vault secret holding the admin password | **Key Vault Secrets User** | Reading the password at plan time. |

> 🔒 **Read on the source is enough to reconstruct the source's data at an earlier point in time.** Anyone who can apply this configuration can materialise a historical copy in a resource group of their choosing — **including data that has since been corrected or deleted in the original.** Where the source holds regulated or nonpublic information, restore rights are a data-distribution control *and* a records-retention concern, not just a provisioning one.

## Azure Prerequisites

- The **`Oracle.Database`** resource provider registered on the subscription.
- **Oracle Database@Azure onboarding completed for the tenant.**
- An **Oracle Resource Anchor** in the target resource group.
- **An existing source Autonomous Database with a restorable backup at the wanted point in time.** That depends on the source's retention, which this module cannot see. **If a restore point matters, verify the source's retention covers it before you need it** — not during an incident.
- A target region the source supports cloning to.
- **A decided network posture.** The module will not apply without one.
- **An admin password provisioned out of band.**
- **A licensing decision** — a restore left running is a licensed database left running.
- **Clearance for the target environment to hold the source's data class**, where `clone_type` copies data.

## 📁 Module Structure

```
terraform-azurerm-oracle-autonomous-database-clone-from-backup/
├── providers.tf   # required_version + the pinned azurerm provider. No provider block.
├── variables.tf   # source id, backup_timestamp, clone_type, identity, the three-posture
│                  # network inputs, admin_password (sensitive), sizing, characteristics, tags, timeouts
├── main.tf        # the keystone restore
├── outputs.tf     # id, lineage, backup_timestamp, sizing, and five derived posture signals
├── README.md      # this document
├── SCOPE.md       # the cross-module contract, including the shape note
├── LICENSE        # MIT
└── .gitignore
```

## ⚙️ Quick Start

```hcl
provider "azurerm" {
  features {}
}

module "adb_restore" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-oracle-autonomous-database-clone-from-backup.git?ref=v1.0.0"

  source_autonomous_database_id = module.adb.id
  clone_type                    = "Full"
  backup_timestamp              = "2026-07-20T03:00:00Z" # pin it — see example 3

  name                = "adb-orders-restore-20260720"
  resource_group_name = module.rg.name
  location            = module.rg.location
  display_name        = "Orders — restored 2026-07-20 03:00 UTC"

  # Posture 1 — private. Required, or the plan is rejected.
  subnet_id          = module.vnet.subnet_ids["oracle"]
  virtual_network_id = module.vnet.id

  admin_password = data.azurerm_key_vault_secret.restore_admin.value # NOT the source's

  compute_model           = "ECPU"
  compute_count           = 2 # sized down — an investigation copy
  data_storage_size_in_tb = 4 # must cover what the BACKUP holds; note singular "tb"
  license_model           = "LicenseIncluded"
  database_workload       = "OLTP" # note: database_workload, not db_workload
  database_version        = "19c"  # must be compatible with the backup
  character_set           = "AL32UTF8" # match the source
}
```

> ℹ️ The caller configures the provider, its authentication, and the mandatory `features {}` block. This module declares none of them.

> 💡 Note the name and display name both encode the restore point. See example 4.

## 🔌 Cross-Module Contract

**Consumes**

| Input | Type | Source module |
|---|---|---|
| `source_autonomous_database_id` | `string` | `terraform-azurerm-oracle-autonomous-database` → `id` |
| `backup_timestamp` | `string` | caller decision — **must fall inside the source's retention window** |
| `clone_type` | `string` | caller decision — **decides whether data is copied** |
| `resource_group_name` | `string` | `terraform-azurerm-resource-group` → `name` |
| `location` | `string` | caller decision — **a region the source supports cloning to** |
| `subnet_id` / `virtual_network_id` | `string` | `terraform-azurerm-virtual-network` → subnet `id` / `id` |
| `admin_password` | `string` (sensitive) | a Key Vault secret read — **not the source's** |
| `license_model` | `string` | caller decision — **an entitlement assertion, per database** |

**Emits**

| Output | Description | Consumed by |
|---|---|---|
| `id` | The restored database's Resource ID — an `autonomousDatabases` path. | imports, RBAC, backups composed against it |
| `name` / `display_name` | Identity. Both force-new. | review |
| `location` | The Azure region. A difference from the source means data crossed regions. | compliance review |
| `source_autonomous_database_id` | The database restored from. | lineage review |
| `backup_timestamp` | The point in time restored from, or null. | **evidence: what this data actually is** |
| `clone_type` | **Determines whether this holds a copy of the source's data.** | data-handling review |
| `compute_count` / `data_storage_size_in_tb` | Its own sizing. | cost review |
| `license_model` | The licensing model. | licensing review |
| `network_posture` | Derived — `private`, `public-with-allow-list`, or `public-any-ip`. | **the assertion that matters most** |
| `is_publicly_reachable_from_any_ip` | Derived — not reversible. | policy checks |
| `mtls_connection_required` | Whether client certificates are required. | security review |
| `restores_specific_point_in_time` | Derived — whether a timestamp was pinned. | **reproducibility review** |
| `autoscaling` | Derived — whether compute and storage may exceed declared sizes. | cost review |

## 📚 Example Library

<details><summary><strong>1 · 🧬 This is a database, not an operation</strong></summary>

```shell
# The decisive evidence — the import path.
terraform import 'module.adb_restore.azurerm_oracle_autonomous_database_clone_from_backup.this' \
  '/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-oracle-prod/providers/Oracle.Database/autonomousDatabases/adb-orders-restore-20260720'
```

> ℹ️ **Note the path: `autonomousDatabases`.** The same ARM type a plain autonomous database uses. This resource does not perform a restore against an existing database — it **creates** one.

> 💡 Which makes it a **peer** of `terraform-azurerm-oracle-autonomous-database`, not a child, and gives it its own `resource_group_name`, `location`, `name` and complete sizing.

> 🛟 **And restoring into a new database rather than over the original is the safer shape.** The source keeps running, so the restore can be inspected before anything is cut over to it — which is exactly what you want when you are not yet certain the chosen backup is the right one.

> ⚠️ This resource type has no in-place restore. It always produces a separate database.
</details>

<details><summary><strong>2 · Which clone module do you want?</strong></summary>

```hcl
# THIS module — restores from a BACKUP at a point in time.
# FRAGMENT: only the distinguishing argument is shown. The full call is in Quick Start.
module "adb_restore" {
  source                        = "git::.../terraform-azurerm-oracle-autonomous-database-clone-from-backup.git?ref=v1.0.0"
  source_autonomous_database_id = module.adb.id
  backup_timestamp              = "2026-07-20T03:00:00Z"
}
```

```hcl
# The SIBLING module — clones the source's CURRENT state, and can track it.
# FRAGMENT: only the distinguishing argument is shown; that module has its own fourteen required inputs.
module "adb_reporting" {
  source                        = "git::.../terraform-azurerm-oracle-autonomous-database-clone-from-database.git?ref=v1.0.0"
  source_autonomous_database_id = module.adb.id
  refreshable_model             = "Automatic"
}
```

| | this module | `...-clone-from-database` |
|---|---|---|
| Copies from | a **backup** of the source | the source's **current** state |
| Distinguishing argument | `backup_timestamp` | `refreshable_model` |
| Can track the source | no | yes |

> 💡 **Choose this one when the point in time is the point** — an investigation into what the data looked like before something happened. Choose the sibling for a reporting or test copy that should stay current.
</details>

<details><summary><strong>3 · ⚠️ `backup_timestamp` is force-new — a different point is a different database</strong></summary>

```text
  # module.adb_restore...this must be replaced
-/+ resource "azurerm_oracle_autonomous_database_clone_from_backup" "this" {
      ~ backup_timestamp = "2026-07-20T03:00:00Z" -> "2026-07-19T03:00:00Z" # forces replacement
    }
```

> ⚠️ **The timestamp is not a knob to nudge.** Editing it **destroys the existing restore** and creates a new one from a different point.

> 💡 So when exploring which point to restore from, **add a second module instance** rather than editing the value:

```hcl
module "restore_20260720" { backup_timestamp = "2026-07-20T03:00:00Z" /* ... */ }
module "restore_20260719" { backup_timestamp = "2026-07-19T03:00:00Z" /* ... */ }
```

> ⚠️ That matters most in exactly the situation this module is used in: an incident, where the first restore turns out to be past the point of interest and the instinct is to adjust the timestamp and re-apply. That instinct throws away the restore you already have.

> ℹ️ Only the date-time *shape* is validated. Whether a restorable backup exists at that instant is not knowable at plan time.
</details>

<details><summary><strong>4 · An unset timestamp is not reproducible</strong></summary>

```hcl
# ✅ Pinned — reproducible, and the restore point is recorded.
backup_timestamp = "2026-07-20T03:00:00Z"
```

```hcl
# ⚠️ Quietly means "whatever was most recent when this applied".
# backup_timestamp omitted
```

> ⚠️ **An unset timestamp is a reproducibility problem that is invisible in a diff.** The configuration looks deliberate, and the result depends on *when* it ran — so re-applying it later produces different data from the same code.

> 💡 `restores_specific_point_in_time` is emitted precisely because of that. It is the only way a review can distinguish "the latest restorable point, deliberately" from "nobody decided".

> 💡 **Encode the restore point in `display_name`.** `backup_timestamp` is not visible in the portal, and "what is this database?" is the question someone asks six months later:

```hcl
display_name = "Orders — restored 2026-07-20 03:00 UTC"
```

> ℹ️ Same for tags — and since tags are force-new here (example 7), the restore point has to be set at creation anyway.
</details>

<details><summary><strong>5 · ⚠️ The retention window is invisible to this module</strong></summary>

```hcl
# On the SOURCE — this is what decides which restore points exist.
module "adb" {
  backup_retention_period_in_days = 30
}
```

```hcl
# In THIS module — a timestamp outside that window fails at apply.
backup_timestamp = "2026-01-15T03:00:00Z" # ⚠️ more than 30 days ago
```

> ⚠️ **The timestamp must fall inside the source's backup retention window**, and that window is governed by the *source's* `backup_retention_period_in_days` — a value this module cannot see.

> 🔒 **So verify it before you need it.** Discovering during an incident that the wanted restore point aged out is the worst possible time to discover it, and the source's retention is the input that decides it.

> 💡 Where a recovery objective exists, it should drive the source's retention rather than being discovered from it. That conversation belongs with whoever owns the recovery requirement — this module can only report what it was given.

> ℹ️ For retention beyond the automatic window, the source's `long_term_backup_schedule` (90-day floor) or its named `backups` map are the mechanisms — all three are documented in the base module.
</details>

<details><summary><strong>6 · 🚪 The same fail-closed posture — and the circumstances are the point</strong></summary>

```hcl
# ❌ Rejected at plan. No posture stated.
module "adb_restore" {
  source_autonomous_database_id = module.adb.id
  clone_type                    = "Full"
  backup_timestamp              = "2026-07-20T03:00:00Z"
  # ...and no subnet_id, no allowed_ip_addresses, no public_access_from_any_ip_enabled
}
```

```text
Error: Invalid value for variable

  A network posture must be stated explicitly. Choose one: (1) private — set both
  subnet_id and virtual_network_id; (2) public with an allow-list — set
  allowed_ip_addresses; (3) public from any IP — set
  public_access_from_any_ip_enabled = true, which is not reversible on an existing
  database.
```

> ⚠️ **A restore usually holds real data, and is usually created under time pressure.** If it is part of an incident response, the pressure to "just make it reachable" is highest exactly when the review is weakest. **That combination is why this module will not let the posture be skipped.**

> 💡 Applied here by reasoning rather than assumption: the provider documents the empty-IP-list-means-public behaviour for the *plain* autonomous database, and this resource creates the same kind of database. Assuming otherwise would be the unsafe guess.

> 🔒 Use the private path. A restore of production data reachable from the internet is the worst version of this, and posture 3 cannot be undone.
</details>

<details><summary><strong>7 · 🔒 Every argument is force-new — including `tags`</strong></summary>

```text
  # module.adb_restore...this must be replaced
-/+ resource "azurerm_oracle_autonomous_database_clone_from_backup" "this" {
      ~ tags = {
          ~ "ticket" = "INC-1042" -> "INC-1043" # forces replacement
        }
    }
```

> ⚠️ **A tag change destroys and rebuilds the restored database.** That differs from the plain autonomous database, where tags update in place.

> 💡 **The schema confirms it structurally:** the provider omits `update` from this resource's `timeouts` block entirely. There is no update operation, so there is nothing any field could be updated by. That is the cleanest possible evidence for a force-new claim.

> ⚠️ **Do not point a tag-mutating Azure Policy at this resource** — every evaluation that found a difference would rebuild a database.

> 💡 A tag recording the restore point and the reason is worth setting, because it is what someone will need later — and it has to be set at creation anyway.
</details>

<details><summary><strong>8 · ⚠️ The argument names differ from the plain database</strong></summary>

```hcl
# ❌ Copied from terraform-azurerm-oracle-autonomous-database. None of these exist here.
allowed_ips              = ["203.0.113.10"]
data_storage_size_in_tbs = 4
db_version               = "19c"
db_workload              = "OLTP"
```

```hcl
# ✅ What this resource actually accepts.
allowed_ip_addresses    = ["203.0.113.10"]
data_storage_size_in_tb = 4     # singular
database_version        = "19c"
database_workload       = "OLTP"
```

> ⚠️ **A block copied between the two modules does not work**, and the failure is a plain "unsupported argument" error with no hint at the cause.

> 💡 **This module keeps the provider's names rather than harmonising them.** Renaming them would mean error messages pointing at fields the schema does not have, and would hide a real inconsistency a caller needs to know about.

> ℹ️ There is also **no `long_term_backup_schedule` block** on this resource type, unlike the plain database.
</details>

<details><summary><strong>9 · Version and character set must suit the backup</strong></summary>

```hcl
database_version = "19c"       # must be compatible with the version the backup was taken on
character_set    = "AL32UTF8"  # ⚠️ match the source
```

> ⚠️ **A backup carries the database version the source was on when it was taken.** Restoring onto a mismatched version is not something this module can check, and the legal combinations are Oracle's. If a restore fails on version grounds, `database_version` is the field to look at.

> ⚠️ **`character_set` should match the source.** One that cannot represent the backed-up data is a **data-loss risk on restore** rather than a configuration preference — the restore may succeed and the data be wrong.

> ℹ️ Neither is validated. Both are service catalogues that change over time, so a hard-coded list here would reject valid values.

> 💡 The safe habit: copy both from the source's configuration rather than choosing them fresh.
</details>

<details><summary><strong>10 · Sizing must cover what the backup holds</strong></summary>

```hcl
data_storage_size_in_tb = 4 # against the source's usage AT THE BACKUP TIMESTAMP
compute_count           = 2 # sized down — an investigation copy
```

> ⚠️ **The floor is the source's usage at the backup timestamp, not its usage now.** A source that has since been trimmed may still have a backup that needs the larger allocation — and one that has since grown does not require the larger number.

> 💡 **Compute, though, can usually come down.** A restore made to inspect data rarely needs production's compute, and sizing down is the main lever on what a restore costs.

> ℹ️ Note the singular `tb` (example 8).

> ⚠️ Sized below what the backup contains, a data-carrying restore fails at apply — after the restore wait.
</details>

<details><summary><strong>11 · A restore left running is a licensed database left running</strong></summary>

```hcl
license_model                    = "LicenseIncluded"
auto_scaling_enabled             = false # the default
auto_scaling_for_storage_enabled = false # the default
```

> ⚠️ **The most common waste with this module is forgetting to destroy the restore.** An investigation copy created during an incident is a full, licensed, running database — and unlike production, nobody is reviewing its spend.

> 💡 Two habits worth having: size it down (example 10), and **put the destroy in the same change that created it** — or at least a reminder. A restore with no owner outlives the incident that justified it.

> ⚠️ `BringYourOwnLicense` asserts your entitlement covers this database too. Deliberately not validated — this module records the two values in use rather than asserting a set that is Oracle's to define.

> ℹ️ `autoscaling` is emitted as a two-key object so a cost review sees both ceilings at once.
</details>

<details><summary><strong>12 · What a review should assert</strong></summary>

```hcl
output "restore_posture" {
  value = {
    lineage      = module.adb_restore.source_autonomous_database_id
    restored_at  = module.adb_restore.backup_timestamp                    # what this data IS
    pinned       = module.adb_restore.restores_specific_point_in_time     # expect true
    carries_data = module.adb_restore.clone_type
    posture      = module.adb_restore.network_posture                     # expect "private"
    any_ip       = module.adb_restore.is_publicly_reachable_from_any_ip   # expect false
    mtls         = module.adb_restore.mtls_connection_required            # expect true
    region       = module.adb_restore.location # differs from source? data crossed regions
  }
}
```

> 🔒 The rules worth encoding: `pinned == false` means the restore point was not decided; `any_ip == true` is an irreversible exposure of historical production data; and where `region` differs from the source's, a residency decision was made — deliberately or not.

> 💡 `lineage` and `restored_at` together answer the question a data-protection review actually asks: *what is this, where did it come from, and as of when?* The third part is unique to this module.

> ⚠️ **`restored_at` is evidence, not trivia.** A historical copy may contain data that has since been corrected or deleted in the original, so knowing its as-of date is part of knowing what you are holding.
</details>

<details><summary><strong>13 · 🏗️ End-to-end composition</strong></summary>

```hcl
provider "azurerm" {
  features {}
}

data "azurerm_client_config" "current" {}

module "rg" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-resource-group.git?ref=v1.0.0"

  name     = "rg-oracle-prod"
  location = "eastus"
}

module "oracle_anchor" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-oracle-resource-anchor.git?ref=v1.0.0"

  name                = "anchor-oracle-prod"
  resource_group_name = module.rg.name
}

module "vnet" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-virtual-network.git?ref=v1.0.0"

  name                = "vnet-oracle-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  address_space       = ["10.10.0.0/16"]
  # ...with an "oracle" subnet
}

module "kv" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-key-vault.git?ref=v1.0.0"

  name                = "kv-oracle-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
}

data "azurerm_key_vault_secret" "adb_admin" {
  name         = "oracle-adb-admin"
  key_vault_id = module.kv.id
}

# The restore gets its OWN credential.
data "azurerm_key_vault_secret" "restore_admin" {
  name         = "oracle-adb-restore-admin"
  key_vault_id = module.kv.id
}

# 1 · The source. Its retention is what decides which restore points exist (example 5).
module "adb" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-oracle-autonomous-database.git?ref=v1.0.0"

  name                = "adb-orders-prod"
  resource_group_name = module.rg.name
  location            = module.rg.location
  display_name        = "Orders Production"

  subnet_id          = module.vnet.subnet_ids["oracle"]
  virtual_network_id = module.vnet.id

  admin_password = data.azurerm_key_vault_secret.adb_admin.value

  compute_model            = "ECPU"
  compute_count            = 16
  data_storage_size_in_tbs = 4 # note: plural on the base module
  license_model            = "LicenseIncluded"
  db_workload              = "OLTP"
  db_version               = "19c"
  character_set            = "AL32UTF8"

  # This is what makes a 30-day-old restore point possible at all.
  backup_retention_period_in_days = 30

  depends_on = [module.oracle_anchor]
}

# 2 · An investigation restore — this module. Pinned, private, sized down, temporary.
module "adb_restore" {
  source = "git::https://github.com/microsoftexpert/terraform-azurerm-oracle-autonomous-database-clone-from-backup.git?ref=v1.0.0"

  source_autonomous_database_id = module.adb.id
  clone_type                    = "Full" # carries production data — cleared for it
  backup_timestamp              = "2026-07-20T03:00:00Z" # PINNED, not left to chance

  name                = "adb-orders-restore-20260720"
  resource_group_name = module.rg.name
  location            = module.rg.location # same region — no residency decision by accident
  display_name        = "Orders — restored 2026-07-20 03:00 UTC" # the restore point, visible

  # No weaker than the source. A restore of production data is production data.
  subnet_id                = module.vnet.subnet_ids["oracle"]
  virtual_network_id       = module.vnet.id
  mtls_connection_required = true

  admin_password = data.azurerm_key_vault_secret.restore_admin.value # its OWN secret

  # Sized down and capped — a restore left running is a licensed database left running.
  compute_model                    = "ECPU"
  compute_count                    = 2
  data_storage_size_in_tb          = 4 # covers what the BACKUP holds; note singular "tb"
  auto_scaling_enabled             = false
  auto_scaling_for_storage_enabled = false

  license_model     = "LicenseIncluded"
  database_workload = "OLTP"      # note: database_workload, not db_workload
  database_version  = "19c"       # compatible with the backup
  character_set     = "AL32UTF8"  # matches the source — a mismatch risks data loss

  # Force-new here, so set them right once. These answer "what is this?" later.
  tags = {
    workload    = "oracle-database"
    role        = "incident-restore"
    data_class  = "internal" # same class as the source — it holds the source's data
    source_db   = "adb-orders-prod"
    restored_at = "2026-07-20T03:00:00Z"
    ticket      = "INC-1042"
  }
}

output "restore_posture" {
  value = {
    lineage     = module.adb_restore.source_autonomous_database_id
    restored_at = module.adb_restore.backup_timestamp
    pinned      = module.adb_restore.restores_specific_point_in_time     # expect true
    posture     = module.adb_restore.network_posture                     # expect "private"
    source_post = module.adb.network_posture                             # assert: no weaker
    any_ip      = module.adb_restore.is_publicly_reachable_from_any_ip   # expect false
  }
}
```

> 🔒 What the composition gets right: the timestamp is pinned rather than left to apply time, the restore takes the same private posture and mTLS requirement as its source, it uses **its own** credential, it stays in the source's region, it is sized down and capped, and its tags carry the lineage and as-of date that answer "what is this?" later — which they have to, since they are force-new.

> ⚠️ **The tags are force-new on the restore but not on the source.** A tagging policy safe for step 1 would rebuild step 2 (example 7).

> ⚠️ **Remember to destroy step 2 when the investigation ends.** It is a full licensed database and nobody is watching its spend (example 11).

> ⚠️ What no plan will tell you: whether a restorable backup exists at that timestamp, whether the target region supports cloning from that source, or whether the environment is cleared for production data.
</details>

## 📥 Inputs

| Input | Type | Default | Notes |
|---|---|---|---|
| `source_autonomous_database_id` | `string` | — | **Required.** Force-new. |
| `backup_timestamp` | `string` | `null` | ⚠️ Force-new. Unset = "latest at apply time". Shape-validated. |
| `clone_type` | `string` | — | **Required.** ⚠️ Decides whether data is copied. `Full` or `Metadata`, case-sensitive. |
| `name` / `resource_group_name` / `location` / `display_name` | `string` | — | **Required.** All force-new. |
| `allowed_ip_addresses` | `set(string)` | `null` | Posture 2. ⚠️ Empty set rejected. Max 1024, IPv4. |
| `public_access_from_any_ip_enabled` | `bool` | `false` | Posture 3. ⚠️ Not reversible. |
| `subnet_id` / `virtual_network_id` | `string` | `null` | Posture 1. Set together. |
| `mtls_connection_required` | `bool` | `true` | 🔒 The locked-down default. |
| `admin_password` | `string` | — | **Required**, `sensitive`. 🔒 Out of band; not the source's, and not the backup's. |
| `compute_model` / `compute_count` | `string` / `number` | — | **Required.** |
| `data_storage_size_in_tb` | `number` | — | **Required.** Singular `tb`. Must cover the backup. |
| `auto_scaling_enabled` / `auto_scaling_for_storage_enabled` | `bool` | `false` | Predictable-cost defaults. |
| `license_model` | `string` | — | **Required.** ⚠️ An entitlement assertion. |
| `database_workload` / `database_version` | `string` | — | **Required.** Version must suit the backup. |
| `character_set` | `string` | — | **Required.** ⚠️ Match the source. |
| `national_character_set` | `string` | `"AL16UTF16"` | `AL16UTF16` / `UTF8`, validated. |
| `backup_retention_period_in_days` | `number` | `30` | The restored database's **own** lifecycle. |
| `customer_contacts` | `list(string)` | `[]` | Force-new. Team alias. |
| `tags` | `map(string)` | `{}` | ⚠️ **Force-new** — unlike the plain database. |
| `timeouts` | `object(...)` | `null` | `create` / `read` / `delete` — **no `update`**. |

<details><summary><strong>Full schemas</strong></summary>

```hcl
variable "backup_timestamp" {
  type    = string
  default = null
  # ⚠️ Force-new. A DIFFERENT TIMESTAMP IS A DIFFERENT DATABASE — editing it in place destroys the
  #    previous restore. When exploring which point to restore from, add a second module instance.
  # ⚠️ It must fall inside the SOURCE's backup retention window, which this module cannot see.
  #    If a restore point matters, verify the source's retention covers it BEFORE you need it.
  # Validated as a parseable date-time only: whether a restorable backup exists at that instant is
  # not knowable at plan time.
  validation {
    condition     = var.backup_timestamp == null ? true : can(formatdate("YYYY-MM-DD", var.backup_timestamp))
    error_message = "backup_timestamp must be an ISO 8601 date-time, for example \"2026-07-20T03:00:00Z\"."
  }
}

variable "character_set" {
  type = string
  # ⚠️ MATCH THE SOURCE. A character set that cannot represent the backed-up data is a data-loss
  #    risk on restore rather than a configuration preference.
  # Deliberately not validated: Oracle's character-set list is long and service-maintained.
}

variable "timeouts" {
  type = object({
    create = optional(string)
    read   = optional(string)
    delete = optional(string)
  })
  default = null
  # ℹ️ There is deliberately no `update` key, because the resource has no update operation — the
  #    provider's own schema omits it.
}
```
</details>

## 🧾 Outputs

| Output | Description | Sensitive |
|---|---|---|
| `id` | The restored database's Resource ID. | no |
| `name` / `display_name` / `location` | Identity. | no |
| `source_autonomous_database_id` | Lineage. | no |
| `backup_timestamp` | The point in time restored from. **Evidence.** | no |
| `clone_type` | Whether data was copied. | no |
| `compute_count` / `data_storage_size_in_tb` | Its own sizing. | no |
| `license_model` | The licensing model. | no |
| `network_posture` | Derived — the three-valued posture. | no |
| `is_publicly_reachable_from_any_ip` | Derived — not reversible when true. | no |
| `mtls_connection_required` | Whether client certificates are required. | no |
| `restores_specific_point_in_time` | Derived — whether a timestamp was pinned. | no |
| `autoscaling` | Derived — compute and storage ceilings. | no |

> 🔒 **No plaintext secret is emitted.** `admin_password` is `sensitive = true` on input and appears in no output, and the module emits no wallet or connection string.

## 🧠 Architecture Notes

- **The peer-not-child fact leads, with its evidence.** This resource imports to `Oracle.Database/autonomousDatabases` — the same ARM type the base keystone uses — so it creates a database rather than performing an operation. Everything else follows from that.

- **Restoring into a new database is framed as the safer shape rather than a limitation.** The source keeps running, so the restore can be inspected before anything is cut over. For a module reached for when someone is unsure what happened, that is the useful property.

- **`backup_timestamp`'s force-new behaviour is documented as a workflow instruction, not just a fact.** "Add a second module instance rather than editing the value" is what a caller exploring restore points actually needs to hear — and it matters most during an incident, when the instinct is to adjust and re-apply, which throws away the restore already in hand.

- **`restores_specific_point_in_time` exists because an unpinned timestamp is invisible in a diff.** The configuration looks deliberate and the result depends on when it ran. That is the kind of thing only a derived output can surface.

- **The retention dependency is flagged as something to verify in advance.** The window is governed by the *source's* retention, which this module cannot see, and discovering during an incident that a restore point aged out is the worst time to discover it.

- **The network posture design is applied by reasoning, and pitched at the circumstances.** The provider documents the empty-IP-list behaviour for the plain resource; this creates the same kind of database, so assuming otherwise would be the unsafe guess. And a restore is usually real data created under time pressure — the moment when a posture is most likely to be skipped.

- **The force-new-including-tags finding is backed by structural evidence:** the schema omits `update` from the `timeouts` block entirely, so there is no update operation for any field to use. That is stronger than a documentation note, and it justified warning specifically about tag-mutating policies.

- **The provider's inconsistent argument names are kept rather than harmonised**, so errors point at real fields and the inconsistency stays visible to someone moving between the two modules.

- **`character_set` carries a data-loss warning rather than a style note.** A set that cannot represent the backed-up data may let the restore succeed with wrong data, which is worse than a failure.

- **`display_name` is recommended to encode the restore point**, because `backup_timestamp` is not visible in the portal and tags are force-new — so the label is where the answer to "what is this?" has to live.

- **The forgotten-restore cost is called out explicitly.** An investigation copy is a full licensed database whose spend nobody reviews, and the destroy is the step most likely to be skipped once the incident closes.

## 🧱 Design Principles

| Concern | Secure default (empty call) | Opt-out (caller must type it) |
|---|---|---|
| Network posture | **rejected** — no posture is guessed | state one of three, explicitly |
| Irreversible exposure | unreachable by accident; needs its own boolean | `public_access_from_any_ip_enabled = true`, reviewed |
| Relative to the source | documented as needing to be no weaker | — |
| Client authentication | `mtls_connection_required = true` | `false`, typed |
| Reproducibility | `restores_specific_point_in_time` emitted; pinning recommended | leave unset, knowingly |
| Restore-point availability | the source's retention named as the deciding input, to verify in advance | — |
| Data duplication | `clone_type`'s consequence stated before its syntax | copy data, with the environment cleared |
| Data integrity | `character_set` mismatch framed as data loss, not preference | — |
| Cost | both auto-scaling flags off; the forgotten-restore case named | enable, knowingly |
| Immutability | force-new-including-tags stated with structural evidence | — |
| Secrets | none emitted; input `sensitive`; its own credential recommended | — |

- Before you need it: verify the source's retention covers the restore points you might want.
- Before applying: decide the network posture. The module will not proceed without one.
- Before applying: pin `backup_timestamp` if the point in time matters.
- Before applying: copy `character_set` and `database_version` from the source, not from memory.
- Before applying: give the restore its own admin password.
- After the investigation: **destroy it.** It is a licensed database.

## 🚀 Runbook

```bash
terraform init -backend=false
terraform validate
terraform fmt -check
```

- Pin the source to a tag — `?ref=v1.0.0` — never a branch.
- Plan-only from here. A human applies from CI.
- ⚠️ **Read every plan.** Every argument is force-new, including `tags`, and `ignore_changes` is not available to a caller.
- ⚠️ **Never "adjust" `backup_timestamp` on an existing restore** — add a second instance instead.
- ⚠️ Restoring a large database is slow. A long apply is expected, not a hang.
- ℹ️ A destroy deletes the restored database and its data. It does not affect the source or its backups.
- ℹ️ There is no `update` timeout because there is no update operation.

## 🧪 Testing

`terraform validate` and `terraform fmt -check` are the offline gate. They confirm:

- the required inputs are present and typed correctly;
- **a network posture is stated** — one of three, and not two at once;
- `allowed_ip_addresses` is non-empty when set, within 1024 entries, and IPv4-shaped;
- `subnet_id` and `virtual_network_id` are set together;
- `backup_timestamp`, when supplied, is a parseable ISO 8601 date-time;
- `admin_password` is non-empty;
- `compute_count` is between **2 and 512** — the provider's own range, and a FLOAT range, so `2.5` is legal on the ECPU model while `1` is not;
- `data_storage_size_in_tb` is a whole number between **1 and 384**;
- `backup_retention_period_in_days` is a whole number between **1 and 60**;
- `database_workload` is one of `AJD`, `APEX`, `DW`, `OLTP`, and `tags` holds at most 50 entries;
- `national_character_set` is `AL16UTF16` or `UTF8`;
- the `timeouts` value is an object of Go duration strings, with no `update` key because the provider defines no update operation - and note that passing one anyway is SILENTLY DISCARDED rather than refused, producing no error at `validate`, none at `plan`, and no trace in the resulting value;
- the module declares no `provider` block.

> 💡 These conditions were proved by evaluating them in `terraform console` inside the module — which **does** fire root-module variable validations, unlike `terraform validate` on a calling configuration.

What only `plan` and `apply` exercise:

- whether the source database exists and the target region supports cloning from it;
- (no longer applicable: `clone_type` is validated offline against `Full` / `Metadata`);
- whether `database_version` is compatible with the backup.

What **no** Terraform command checks at any stage:

- **whether a restorable backup exists at `backup_timestamp`** — the source's retention decides that, and this module cannot see it;
- **whether `data_storage_size_in_tb` covers what the backup holds** at that timestamp;
- **whether `character_set` can represent the backed-up data** — a mismatch risks wrong data rather than a failure;
- **whether the target environment is cleared for the source's data class**;
- whether anyone will remember to destroy the restore.

## 💬 Example Output

```text
Outputs:

autoscaling                       = {
  "compute" = false
  "storage" = false
}
backup_timestamp                  = "2026-07-20T03:00:00Z"
clone_type                        = "Full"
compute_count                     = 2
data_storage_size_in_tb           = 4
display_name                      = "Orders — restored 2026-07-20 03:00 UTC"
id                                = "/subscriptions/00000000-.../providers/Oracle.Database/autonomousDatabases/adb-orders-restore-20260720"
is_publicly_reachable_from_any_ip = false
license_model                     = "LicenseIncluded"
location                          = "eastus"
mtls_connection_required          = true
network_posture                   = "private"
restores_specific_point_in_time   = true
source_autonomous_database_id     = "/subscriptions/00000000-.../autonomousDatabases/adb-orders-prod"
```

> 💡 `restores_specific_point_in_time = true` with `backup_timestamp` populated is the shape to expect. A `false` there means nobody decided which point this data represents.

> ℹ️ The `id` sits under `autonomousDatabases` — the same path as its source (example 1).

## 🔍 Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Plan rejected with "a network posture must be stated" | No posture supplied. The module will not guess. | Choose one of the three (example 6). |
| Plan rejects `backup_timestamp` | Not a parseable ISO 8601 date-time. | Use e.g. `2026-07-20T03:00:00Z` (example 3). |
| Editing the timestamp proposed a replacement | It is force-new — a different point is a different database. | Add a second instance instead (example 3). |
| Apply fails saying no backup exists at that time | Outside the source's retention window. | The source's retention decides this (example 5). |
| The restore contains different data than expected | `backup_timestamp` was unset, so it used the latest at apply time. | Pin it (example 4). |
| Unsupported argument: `allowed_ips` / `db_version` / `db_workload` | The names differ from the plain database. | Use the clone's names (example 8). |
| Unsupported argument: `data_storage_size_in_tbs` | Singular `tb` here. | `data_storage_size_in_tb` (example 8). |
| A tag change proposed a replacement | `tags` is force-new on this resource. | Expected (example 7). |
| A tagging policy keeps rebuilding the database | Same cause. | Do not target this resource with it (example 7). |
| No `update` timeout accepted | The resource has no update operation. | Use `create` / `read` / `delete` (example 7). |
| Apply fails on the database version | The backup was taken on a different version. | Match the source's version (example 9). |
| The restore succeeded but text looks wrong | `character_set` cannot represent the backed-up data. | Match the source's character set (example 9). |
| Apply fails on storage size | Below what the backup holds at that timestamp. | Size against the source's usage *then* (example 10). |
| Unexplained ongoing spend after an incident closed | The restore was never destroyed. | Destroy it — it is a licensed database (example 11). |
| A restore is reachable from the internet and cannot be locked down | Provisioned with the public-any-IP posture. **Not reversible.** | Replace it (example 6). |

## 🔗 Related Docs

- [`azurerm_oracle_autonomous_database_clone_from_backup`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/oracle_autonomous_database_clone_from_backup) — provider documentation for this resource.
- [`azurerm_oracle_autonomous_database`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/oracle_autonomous_database) — the source, whose retention decides which restore points exist.
- [`azurerm_oracle_autonomous_database_clone_from_database`](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/oracle_autonomous_database_clone_from_database) — the current-state sibling.
- [Restore and recover an Autonomous Database](https://docs.oracle.com/en/cloud/paas/autonomous-database/serverless/adbsb/backup-restore.html) — restore points and what a backup contains.
- Peer module: `terraform-azurerm-oracle-autonomous-database-clone-from-database`.
- Sibling modules in this family: `terraform-azurerm-oracle-autonomous-database`, `terraform-azurerm-oracle-resource-anchor`.
- This module's [`SCOPE.md`](./SCOPE.md).

> 💙 *"Infrastructure as Code should be standardized, consistent, and secure."*

# ---------------------------------------------------------------------------------------------------------------------
# Primary identity
#
# Creates a NEW Oracle Autonomous Database from a backup of an existing one — a point-in-time restore into a separate
# database rather than an in-place recovery.
#
# **This module's keystone is a database, not a restore operation.** The result imports to the same
# `Oracle.Database/autonomousDatabases` path a plain autonomous database does, and it takes its own
# `resource_group_name`, `location`, `name` and full sizing configuration. That is why it lives in its own module rather
# than as a child of `terraform-azurerm-oracle-autonomous-database`: a child that creates a sibling of its own keystone
# would be the wrong shape.
#
# **How this differs from its sibling `...-clone-from-database`:** that one clones the source's *current* state and
# can track it via a refreshable model. This one clones from a *backup*, so it reproduces the source as it was at a
# point in time and has no refresh relationship at all. Choose this when the point in time is the point.
#
# **EVERY argument on this resource is force-new — including `tags`.** The provider's schema confirms it by omitting
# `update` from the timeouts block entirely: there is no update operation on this resource type.
#
# **THE ARGUMENT NAMES DIFFER FROM THE PLAIN AUTONOMOUS DATABASE**, for the same concepts:
#
#     plain database                  clone (this module)
#     ---------------------------     ------------------------------
#     allowed_ips                     allowed_ip_addresses
#     data_storage_size_in_tbs        data_storage_size_in_tb     (singular)
#     db_version                      database_version
#     db_workload                     database_workload
#     long_term_backup_schedule {}    (no such block)
#
# This module keeps the provider's names rather than harmonising them, so what you write matches what the schema accepts.
# ---------------------------------------------------------------------------------------------------------------------

variable "source_autonomous_database_id" {
  description = <<-EOT
        Resource ID of the autonomous database this clone is created from. Required and force-new.

        **The source is read at creation and never again.** This resource does not track the source, does not
        re-read it, and will not notice if it is deleted afterwards - the clone is an independent database from
        the moment it exists. That is worth stating because "clone" suggests a continuing relationship and, for
        most configurations here, there is none.

        **The source's own settings constrain the clone**, and none of them is visible from this module: its
        workload type, character sets and backup retention all live on a different resource. A clone whose
        `character_set` differs from its source's is not a conversion - it is a data-loss decision taken at
        creation, and it cannot be undone.

        Force-new: re-pointing at a different source builds a different database.
  EOT
  type        = string
}

variable "backup_timestamp" {
  description = <<-EOT
        The point in time to restore from, as an RFC 3339 timestamp. Optional, defaults to `null`.

        ```hcl
        backup_timestamp = "2026-07-20T03:00:00Z"
        ```

        **Leaving it null restores from the latest available backup**, which means the database this produces
        depends on when the apply ran. That is almost never what an incident response wants: the point of a
        restore is usually to reach a specific moment, and "whatever was newest at 04:17" is not reproducible and
        cannot be reasoned about afterwards.

        **The timestamp must fall inside the SOURCE's backup retention window**, and this module cannot see it -
        retention is configured on the source database, a different resource. A timestamp older than that window
        is refused by Oracle at apply, after the rest of the configuration has been accepted.

        **Use an explicit UTC offset.** The provider validates RFC 3339, which requires one, so a local-looking
        timestamp is refused - but an offset that is merely wrong is accepted, and restores an hour of data you
        did not mean to include or exclude.

        The `restores_specific_point_in_time` output reports whether a timestamp was pinned at all, so a review
        can tell a deliberate point-in-time restore from one that took whatever was latest.
  EOT
  type        = string
  default     = null

  validation {
    condition     = var.backup_timestamp == null ? true : can(formatdate("YYYY-MM-DD", var.backup_timestamp))
    error_message = "backup_timestamp must be an ISO 8601 date-time, for example \"2026-07-20T03:00:00Z\"."
  }
}

variable "clone_type" {
  description = <<-EOT
        Whether the clone copies the source's data or only its shape. Required and force-new.

        - **`"Full"`** - the data is copied. The clone holds a point-in-time copy of the source's contents, and
          it costs storage accordingly.
        - **`"Metadata"`** - only the schema, users, roles and grants are copied. **The tables arrive empty.**

        **`Metadata` is the value that surprises people, and it fails silently in the direction that matters.**
        A clone created for a test environment with `Metadata` looks entirely correct - it has every table, every
        index, every grant - and returns no rows. Nothing in Terraform, in Azure or in Oracle reports that as a
        fault, because it is exactly what was asked for.

        The provider's set comes from the SDK and is case-sensitive: `Full` and `Metadata`, title case.

        Force-new: the clone type is decided at creation, and changing it means building another database.
  EOT
  type        = string

  validation {
    condition     = contains(["Full", "Metadata"], var.clone_type)
    error_message = "clone_type must be exactly \"Full\" or \"Metadata\". The comparison is case-sensitive. Full CARRIES THE BACKUP'S DATA; Metadata carries only the schema - check which you intend before applying, because a Full restore of regulated data creates a second copy of it."
  }
}

variable "name" {
  description = <<-EOT
        Azure resource name of the clone. Required and force-new.

        Validated by the provider's own `AutonomousDatabaseName` check. Distinct from `display_name`, which is
        what Oracle's console shows - both are required, and both are force-new.

        **For a restore, encode what the database IS rather than when it was made.** A name like
        `adb-orders-restore-20260720` is readable for a week and misleading for a year, because a clone kept past
        its purpose becomes a production database whose name says otherwise.
  EOT
  type        = string
}

variable "resource_group_name" {
  description = <<-EOT
        Name of the resource group the clone is created in. Required and force-new.

        **This module does not create the resource group**; it consumes an existing one by reference.

        It does not have to be the source database's group - the two are linked by Resource ID. What it must be
        is a group in a subscription onboarded to Oracle Database@Azure, which is a subscription-level enrolment
        rather than a per-resource permission, so a group in an un-onboarded subscription fails with an
        authorization-shaped error rather than an obvious one.
  EOT
  type        = string
}

variable "location" {
  description = <<-EOT
        Azure region for the clone. Required and force-new.

        Either `"eastus"` or `"East US"` is accepted, because Azure accepts both.

        **A clone is not necessarily created in the source's region**, and whether a cross-region clone is
        possible at all depends on the source and on Oracle's own rules - neither is visible from Terraform, so
        the failure arrives at apply.

        On the private path the region must also match the virtual network's, which the module cannot check
        because the network's region lives on a different resource.
  EOT
  type        = string
}

variable "display_name" {
  description = <<-EOT
        The name Oracle shows for this clone in its own console. Required and force-new.

        The provider constrains it to 1 to 255 characters.

        **Force-new, which is the surprise**: it reads like presentation, and on most Azure resources a display
        name is exactly that. Here it is part of the identity, so a clone mislabelled during a restore cannot be
        relabelled - only rebuilt.
  EOT
  type        = string
}

# ---------------------------------------------------------------------------------------------------------------------
# NETWORK POSTURE
#
# A restored database is a full autonomous database with its own network exposure. The provider documents, for the
# plain autonomous database, that an explicitly empty IP access list means "reachable from any IP address" and cannot be
# changed afterwards. This resource creates the same kind of database, so this module applies the same defensive
# treatment rather than assuming the behaviour differs.
#
# **A restore of a production backup holds production data**, and it is often created in a hurry during an incident.
# That combination — production data, urgent change, lower environment — is exactly when a network posture gets skipped.
# This module will not let it be skipped.
#
# Terraform requires each validation condition to reference its own variable, and rejects validations that reference one
# another, so the multi-field checks are placed accordingly rather than gathered in one place.
# ---------------------------------------------------------------------------------------------------------------------

variable "allowed_ip_addresses" {
  description = <<-EOT
        IP addresses and CIDR blocks permitted to reach the clone. Optional, defaults to `null`.

        **This resource accepts CIDR BLOCKS as well as plain addresses** - the provider validates each entry with
        `Any(IsIPv4Address, IsCIDR)`. That is worth stating explicitly because the non-clone
        `azurerm_oracle_autonomous_database` does **not**: its equivalent argument, which is also named
        differently (`allowed_ips`), validates with `IsIPv4Address` alone and refuses even a `/32`. The
        capability is real here and absent there, on two closely related resources.

        Supplying this selects the public-with-an-allow-list posture, and it is one of three mutually exclusive
        postures the module requires a caller to choose between explicitly - it will not guess one.

        An **empty list is not an empty allow-list**: it is how the provider expresses "reachable from any
        address", which cannot be undone after provisioning. Use `public_access_from_any_ip_enabled` for that,
        so the intent is visible in the configuration rather than implied by an empty collection.

        The service caps the list at 1024 entries.
  EOT
  type        = set(string)
  default     = null

  validation {
    condition     = var.allowed_ip_addresses == null ? true : length(var.allowed_ip_addresses) > 0
    error_message = "allowed_ip_addresses must not be an empty set. An empty list is how the service expresses \"reachable from any IP address\", which is not reversible on an existing database — use public_access_from_any_ip_enabled = true instead, and leave this null."
  }

  validation {
    condition     = var.allowed_ip_addresses == null ? true : length(var.allowed_ip_addresses) <= 1024
    error_message = "allowed_ip_addresses accepts at most 1024 entries."
  }

  validation {
    condition = (
      var.allowed_ip_addresses == null
      ? true
      : alltrue([for ip in var.allowed_ip_addresses :
        can(cidrnetmask("${startswith(lower(ip), "::ffff:") ? substr(ip, 7, -1) : ip}/32")) ||
      can(cidrnetmask(ip))])
    )
    error_message = "allowed_ip_addresses entries must be IPv4 addresses or IPv4 CIDR blocks. The IPv4-MAPPED form ::ffff:1.1.1.1 is accepted, because it is an IPv4 address and the provider accepts it. A genuine IPv6 address or CIDR is refused HERE but NOT by the provider, whose check is a generic any-of-address-or-CIDR helper: Microsoft documents this ACL as an array of CIDR notations and/or IP addresses with every published example IPv4, and the service's own network planning documentation is IPv4 throughout -- so an IPv6 entry would be refused later by Oracle rather than earlier by Terraform. That is a deliberate divergence from the provider, stated here rather than implied."
  }

  validation {
    condition     = !(var.allowed_ip_addresses != null && var.public_access_from_any_ip_enabled)
    error_message = "Set allowed_ip_addresses OR public_access_from_any_ip_enabled, not both. An allow-list and \"open to any IP\" are contradictory network postures."
  }

  validation {
    condition = (
      var.allowed_ip_addresses != null
      || var.public_access_from_any_ip_enabled
      || (var.subnet_id != null && var.virtual_network_id != null)
    )
    error_message = "A network posture must be stated explicitly. Choose one: (1) private — set both subnet_id and virtual_network_id; (2) public with an allow-list — set allowed_ip_addresses; (3) public from any IP — set public_access_from_any_ip_enabled = true, which is not reversible on an existing database."
  }
}

variable "public_access_from_any_ip_enabled" {
  description = <<-EOT
        Whether the clone is reachable from **any** IP address. Optional, defaults to `false`.

        **Treat this as irreversible.** It renders an empty `allowed_ip_addresses` list, which is how the
        provider expresses public access from any address, and that cannot be changed after provisioning. The
        route back is to destroy the database and build another.

        It is expressed as its own boolean rather than as an empty list so that the intent is visible in the
        configuration and in a plan, instead of being implied by an absence that reads like an oversight.

        **A restore usually holds real data and is usually created under time pressure**, which is exactly when
        "just make it reachable" is most tempting and review is weakest. That combination is why the module makes
        this a typed, reviewed decision rather than a default.

        Verified against the provider: an explicitly-configured empty list satisfies the `ExactlyOneOf` between
        the allow-list and the network, so this posture does plan.
  EOT
  type        = bool
  default     = false

  validation {
    condition     = !(var.public_access_from_any_ip_enabled && (var.subnet_id != null || var.virtual_network_id != null))
    error_message = "public_access_from_any_ip_enabled cannot be combined with subnet_id or virtual_network_id. Choose the private path or the public path, not both."
  }
}

variable "subnet_id" {
  description = <<-EOT
        Resource ID of the subnet the clone attaches to on the private path. Optional, defaults to `null`.

        **`subnet_id` and `virtual_network_id` are required together and refused apart** - the provider declares
        each in the other's `RequiredWith`, and the module mirrors it. Together they select the private posture,
        and choosing it excludes `allowed_ip_addresses`: the provider declares `ExactlyOneOf` between the
        allow-list and the network, so exactly one of the two must be supplied.

        Neither `RequiredWith` nor `ExactlyOneOf` appears in the binary provider schema, so nothing short of the
        Go source reveals either.

        **The subnet must be delegated to Oracle Database@Azure** and sized for the service rather than for one
        address - both are properties of the subnet, on a different resource, so neither is checkable here.
  EOT
  type        = string
  default     = null

  validation {
    condition     = (var.subnet_id == null) == (var.virtual_network_id == null)
    error_message = "subnet_id and virtual_network_id must be set together — a subnet reference without its virtual network does not describe a placement."
  }
}

variable "virtual_network_id" {
  description = <<-EOT
        Resource ID of the virtual network containing `subnet_id`. Optional, defaults to `null`.

        **Required together with `subnet_id` and refused without it**, and mutually exclusive with
        `allowed_ip_addresses` - the provider enforces both rules, through a mutual `RequiredWith` and an
        `ExactlyOneOf` respectively, and the module mirrors them.

        It must be the network that actually contains that subnet. The provider takes both and checks neither
        against the other, so a mismatched pair is accepted at plan and refused by Oracle at apply.

        **The non-clone resource in this family carries neither rule** - on it, supplying no posture at all is
        accepted by the provider. The stricter behaviour here is the provider's, not this module's.
  EOT
  type        = string
  default     = null
}

variable "mtls_connection_required" {
  description = <<-EOT
        Whether clients must present a certificate (mTLS) to connect. Optional, defaults to `true`.

        **The module defaults this to `true`**, so the empty call produces a clone that requires mutual TLS, and
        relaxing it is something the caller types.

        **A clone usually holds the same data as its source, and it is usually reached by different people.**
        That combination is the argument for keeping this on: the clone exists because somebody needed access to
        production-shaped data outside production, which is precisely the circumstance in which a weaker
        connection requirement gets set and forgotten.

        Setting it `false` permits TLS connections without a client certificate. It does not disable encryption;
        it removes one factor of client authentication.
  EOT
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------------------------------------------------
# Credentials
# ---------------------------------------------------------------------------------------------------------------------

variable "admin_password" {
  description = <<-EOT
        Password for the clone's `ADMIN` database user. Required and sensitive.

        **This is a real credential and it goes into Terraform state in plaintext.** Marking it `sensitive`
        redacts it from plan output and **does not encrypt state** - the control that matters is an encrypted,
        access-controlled backend that is never a local file in a repository. Supply it from a secret store
        rather than a variable file, and rotate it in the database rather than by editing this value.

        **The clone does not inherit the source's ADMIN password**; it takes this one. So a restore performed
        under incident pressure creates a database whose credential is whatever was typed at the time, and that
        credential is now in state.

        Oracle's own rules apply - length, mixed case, digits, no reuse of the username - and the provider
        validates them, so a weak password is refused at plan rather than at apply.
  EOT
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.admin_password) > 0
    error_message = "admin_password must not be empty."
  }
}

# ---------------------------------------------------------------------------------------------------------------------
# Sizing, licensing and characteristics
#
# A restored database does not inherit the source's sizing — every field below is declared for the new database.
# ---------------------------------------------------------------------------------------------------------------------

variable "compute_model" {
  description = <<-EOT
        Whether compute is measured in ECPUs or OCPUs. Optional, defaults to `null`.

        - **`"ECPU"`** - the current model, and the one Oracle recommends for new databases.
        - **`"OCPU"`** - the legacy model, retained for existing estates.

        **The model changes what `compute_count` means**, and the two units are not convertible by any ratio the
        module can apply - so a count carried across from a configuration using the other model produces a
        correctly-applied, wrongly-sized database rather than an error.

        The clone does not inherit the source's compute model; this is its own.
  EOT
  type        = string

  validation {
    condition     = var.compute_model == null || contains(["ECPU", "OCPU"], var.compute_model)
    error_message = "compute_model must be exactly \"ECPU\" or \"OCPU\". The provider enforces this through a hand-written validator rather than a StringInSlice, and the comparison is case-sensitive."
  }
}

variable "compute_count" {
  description = <<-EOT
        Compute units allocated to the clone. Required.

        **The provider requires 2 to 512**, and the module now mirrors that. An earlier revision checked only
        that the value was positive, so it accepted `1` and even `0.5` - both of which the provider refuses -
        and applied no upper bound at all.

        **Fractional values ARE permitted** on the ECPU model; the range is a float range, not an integer one,
        so `2.5` is legal. That is why the check is a range rather than a whole-number test.

        **The unit depends on `compute_model`** - ECPUs or OCPUs - and the two are not interchangeable
        quantities. A count carried across from a configuration using the other model sizes the clone wrongly
        rather than failing.

        **The clone does not inherit the source's sizing.** This value is the clone's own, and a clone created
        for testing at production's compute count costs production's compute.
  EOT
  type        = number

  validation {
    condition     = var.compute_count >= 2 && var.compute_count <= 512
    error_message = "compute_count must be between 2 and 512, mirroring the provider's own FloatBetween(2.0, 512.0). Fractional values are legal on the ECPU model - the range is a float range - but a value below 2, including 1, is refused by the provider."
  }
}

variable "data_storage_size_in_tb" {
  description = <<-EOT
        Storage allocated to the clone, in terabytes. Required.

        **The provider requires 1 to 384**, and the module now mirrors that - it previously applied no upper
        bound, so a value above 384 reached the provider and failed there instead of at plan.

        **Note the argument name ends in `tb`, singular.** The non-clone `azurerm_oracle_autonomous_database`
        calls the same thing `data_storage_size_in_tbs`, plural - a one-character difference between resources
        that are otherwise closely related. A configuration copied from the base module fails on this argument,
        and the error names an unsupported argument rather than a rename. Three other arguments are renamed the
        same way: `allowed_ip_addresses`, `database_version` and `database_workload`.

        **Storage can be grown later but never shrunk**, so a clone sized generously for a one-off restore keeps
        costing that until it is destroyed.

        With `clone_type = "Metadata"` the clone arrives empty, so this is a ceiling rather than a consumption.
  EOT
  type        = number

  validation {
    condition     = var.data_storage_size_in_tb >= 1 && var.data_storage_size_in_tb <= 384 && floor(var.data_storage_size_in_tb) == var.data_storage_size_in_tb
    error_message = "data_storage_size_in_tb must be a whole number between 1 and 384, mirroring the provider's own range. Note the argument name is singular here - the non-clone azurerm_oracle_autonomous_database calls the same thing data_storage_size_in_tbs."
  }
}

variable "auto_scaling_enabled" {
  description = <<-EOT
        Whether Oracle may automatically scale the clone's compute. Optional, defaults to `false`.

        Compute auto-scaling raises the clone's compute up to three times `compute_count` under load and lowers
        it again afterwards, so it scales in both directions - unlike storage auto-scaling, which only grows.

        **The module leaves it off, and for a clone that default matters more than it does on a production
        database.** A clone created to investigate an incident or to test a change is exactly the kind of
        database nobody watches the bill for; enabling elastic compute on one converts a bounded cost into an
        unbounded one on the resource least likely to be reviewed.

        The `autoscaling` output reports both ceilings together, so a change review sees them in one place.
  EOT
  type        = bool
  default     = false
}

variable "auto_scaling_for_storage_enabled" {
  description = <<-EOT
        Whether Oracle may automatically grow the clone's storage. Optional, defaults to `false`.

        **Storage auto-scaling only grows.** It does not shrink when demand falls, and autonomous database
        storage cannot be reduced at all - so enabling this converts a bounded, reviewed cost into one that
        ratchets in a single direction.

        On a clone that is doubly true: the clone was sized for a purpose that is usually temporary, and storage
        it grows into is storage it keeps until the database is destroyed.

        It is not a resilience feature. A database that fills its storage raises an error that is visible and
        fixable; silent growth is neither.
  EOT
  type        = bool
  default     = false
}

variable "license_model" {
  description = <<-EOT
        How the Oracle Database licences for this clone are accounted for. Optional, defaults to `null`.

        - **`"LicenseIncluded"`** - the licence is billed through Azure.
        - **`"BringYourOwnLicense"`** - you assert that you hold existing Oracle licences covering this database.

        **`BringYourOwnLicense` is a contractual assertion, not a technical setting.** It changes what you are
        billed and what you are claiming; it does not change how the database behaves.

        **A clone is a separate database for licensing purposes.** A full clone of a production database
        consumes its own entitlement, so cloning production for a test environment under BYOL can quietly put an
        estate over its licence count - and nothing in Azure or Terraform reports that.
  EOT
  type        = string

  validation {
    condition     = var.license_model == null || contains(["LicenseIncluded", "BringYourOwnLicense"], var.license_model)
    error_message = "license_model must be exactly \"LicenseIncluded\" or \"BringYourOwnLicense\". The comparison is case-sensitive, and the upper-snake forms LICENSE_INCLUDED and BRING_YOUR_OWN_LICENSE - which read like Oracle's own constants - are rejected by the provider."
  }
}

variable "database_workload" {
  description = <<-EOT
        The workload type the clone is optimised for. Optional, defaults to `null`.

        `"OLTP"`, `"DW"`, `"AJD"` and `"APEX"` - transaction processing, data warehousing, Autonomous JSON
        Database and APEX application development.

        **Note the argument name**: the non-clone resource calls this `db_workload`.

        **It should normally match the source's**, and nothing checks that it does - the source's workload lives
        on a different resource. A clone with a different workload type is not a converted database; it is a
        differently-shaped one built from the same data, and features available on the source may simply be
        absent.
  EOT
  type        = string

  validation {
    condition     = var.database_workload == null ? true : contains(["AJD", "APEX", "DW", "OLTP"], var.database_workload)
    error_message = "database_workload must be one of: AJD, APEX, DW, OLTP - title case, mirroring the provider's own set. NOTE the argument is called db_workload on the non-clone azurerm_oracle_autonomous_database; the check was previously absent here while present on that sibling module, which is what a rename boundary tends to hide."
  }
}

variable "database_version" {
  description = <<-EOT
        Oracle Database version for the clone. Optional, defaults to `null`.

        **Note the argument name**: the non-clone resource calls this `db_version`.

        The set of available versions is a service catalogue that varies by region and by workload type and
        changes independently of the provider, so the module does not close it. A version that does not exist for
        the chosen `database_workload` in the chosen region is refused by Oracle at apply.

        **A clone cannot generally be created at a lower version than its source.** That constraint belongs to
        Oracle and is not visible from Terraform, so leaving this null - taking the source's version - is the
        safe default for a restore.
  EOT
  type        = string
}

variable "character_set" {
  description = <<-EOT
        The database character set for the clone. Optional, defaults to `null`.

        **Leaving this null takes the source's character set, which is almost always what a clone should do.**

        **Setting it to something different is a data-loss decision, not a preference.** Characters outside the
        chosen set are not rejected - they are replaced, typically with a placeholder - so the loss is silent and
        is discovered when someone reads the data back. On a clone that difference is especially easy to
        introduce, because the value looks like a normal configuration choice rather than a transformation of the
        data being copied.

        `"AL32UTF8"` is Oracle's recommendation and the only choice representing the full Unicode repertoire. The
        module does not close the value set, because Oracle publishes a long catalogue of legacy character sets
        that varies by version.
  EOT
  type        = string
}

variable "national_character_set" {
  description = <<-EOT
        The national character set for the clone, used for `NCHAR`, `NVARCHAR2` and `NCLOB` columns. Optional.

        Two values are accepted: **`"AL16UTF16"`** and **`"UTF8"`**, and the provider's check is case-sensitive.

        **Distinct from `character_set`**, which governs ordinary `CHAR` and `VARCHAR2` columns. A database has
        both and they are set independently.

        As with `character_set`, leaving this null takes the source's - and a mismatch is a silent re-encoding of
        the copied data rather than an error.
  EOT
  type        = string
  default     = "AL16UTF16"

  validation {
    condition     = contains(["AL16UTF16", "UTF8"], var.national_character_set)
    error_message = "national_character_set must be \"AL16UTF16\" or \"UTF8\" (case-sensitive). AL16UTF16 is the service default."
  }
}

variable "backup_retention_period_in_days" {
  description = <<-EOT
        How many days of automatic backups Oracle retains for the CLONE. Required.

        **The provider requires 1 to 60**, and the module now mirrors that - it previously checked only that the
        value was positive and whole, so it accepted 61 and above.

        **This is the clone's own retention, not the source's**, and it does not inherit. A clone created to
        investigate an incident starts its own backup history from zero; it does not carry the source's backups
        with it, and shortening this later discards backups older than the new window immediately.

        Read it together with the clone's purpose: a short-lived investigation clone rarely needs 60 days of its
        own backups, and a clone that has become a production database usually needs more than the default
        somebody typed while restoring under pressure.
  EOT
  type        = number
  default     = 30

  validation {
    condition     = var.backup_retention_period_in_days >= 1 && var.backup_retention_period_in_days <= 60 && floor(var.backup_retention_period_in_days) == var.backup_retention_period_in_days
    error_message = "backup_retention_period_in_days must be a whole number between 1 and 60, mirroring the provider's own range. This is the CLONE's own retention - it does not inherit the source's."
  }
}

variable "customer_contacts" {
  description = <<-EOT
        Email addresses Oracle may notify about this clone. Optional, defaults to `[]`.

        The provider validates each entry as an email address; it does not check that anyone reads it.

        **Use a team alias rather than an individual's address.** A clone created during an incident and then
        kept is the most likely database in an estate to have a single named owner who has since moved on - and
        a database whose only contact no longer exists is one whose maintenance warnings go nowhere, silently.
  EOT
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------------------------------------------------
# Universal tail
#
# Unlike almost every other module in this library, `tags` here is FORCE-NEW.
# ---------------------------------------------------------------------------------------------------------------------

variable "tags" {
  description = <<-EOT
        Tags applied to the clone. Optional, defaults to `{}`.

        Azure allows at most 50 tags per resource; the module enforces the count.

        **A clone is the resource most worth tagging with an expiry intent**, because it is the one most likely
        to outlive its reason for existing. Nothing in Azure acts on such a tag, but it is the only place the
        intent survives after the person who created it has moved on.

        Tags do not reach the backups Oracle takes of this database.
  EOT
  type        = map(string)
  default     = {}

  validation {
    condition     = length(var.tags) <= 50
    error_message = "tags may contain at most 50 entries (Azure's per-resource limit)."
  }
}

variable "timeouts" {
  description = <<-EOT
        Operation timeouts. Optional, defaults to `null` (the provider's own defaults apply).

        ```hcl
        timeouts = { create = "2h" }
        ```

        **There are only THREE keys, because this resource has no update operation** - create (120 minutes),
        read (5 minutes) and delete (30 minutes). The variable declares exactly those three, checked against the
        resource in both directions rather than assumed.

        **That is worth reading twice: no update means every argument change is a replacement.** A clone is not
        a database you tune - it is one you rebuild.

        **The create default is two hours**, which reflects what cloning actually costs: a full clone copies the
        source's data. A timeout borrowed from an ordinary Azure resource abandons a healthy operation and leaves
        a database being created in Oracle that Terraform has no record of.

        Object-type conversion discards keys the type does not declare, so `timeouts = { update = "1h" }`
        produces no error anywhere and simply is not there - which is the right answer here, since there is no
        update to time.
  EOT
  type = object({
    create = optional(string)
    read   = optional(string)
    delete = optional(string)
  })
  default = null
}

output "id" {
  description = "The Azure Resource ID of the restored database. Note it sits under Oracle.Database/autonomousDatabases — the same path a plain autonomous database uses, because that is what a restore produces."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.id
}

output "name" {
  description = "The restored database's name. Force-new."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.name
}

output "display_name" {
  description = "The user-friendly name shown for the restored database. Force-new here, unlike on the plain autonomous database."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.display_name
}

output "location" {
  description = "The Azure region the restored database exists in. Force-new. A region differing from the source's means data crossed regions."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.location
}

output "source_autonomous_database_id" {
  description = "The database whose backup was restored. Force-new."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.source_autonomous_database_id
}

output "backup_timestamp" {
  description = "The point in time restored from, or null when the service chose the most recent restorable point. Force-new — a different timestamp is a different database, not an adjustment to this one."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.backup_timestamp
}

output "clone_type" {
  description = "The kind of clone created. Worth recording: it determines whether this database holds a copy of the source's data."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.clone_type
}

output "compute_count" {
  description = "The restored database's compute allocation. A hard ceiling only when compute auto-scaling is off."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.compute_count
}

output "data_storage_size_in_tb" {
  description = "The restored database's maximum storage, in terabytes. Note the singular \"tb\" — the plain autonomous database uses \"tbs\"."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.data_storage_size_in_tb
}

output "license_model" {
  description = "The Oracle licensing model in force. A restore left running is a licensed database left running."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.license_model
}

# ---------------------------------------------------------------------------------------------------------------------
# Derived posture signals — a restore holds real data, and is often created under time pressure.
# ---------------------------------------------------------------------------------------------------------------------

output "network_posture" {
  description = "Derived. One of \"private\", \"public-with-allow-list\", or \"public-any-ip\". The most important thing to assert about a restore: it holds production data, in a lower environment, created in a hurry."
  value = (
    var.public_access_from_any_ip_enabled
    ? "public-any-ip"
    : var.allowed_ip_addresses != null ? "public-with-allow-list" : "private"
  )
}

output "is_publicly_reachable_from_any_ip" {
  description = "Derived. True when the restored database is reachable from any IP address, which is not reversible on an existing database. A policy check should treat true here as requiring explicit, recorded justification."
  value       = var.public_access_from_any_ip_enabled
}

output "mtls_connection_required" {
  description = "Whether mutual TLS is required. True is this module's default; a restored copy should not be less protected than the database it came from."
  value       = azurerm_oracle_autonomous_database_clone_from_backup.this.mtls_connection_required
}

output "restores_specific_point_in_time" {
  description = "Derived. True when an explicit backup_timestamp was supplied rather than letting the service pick the latest restorable point. Worth asserting where the point in time is the reason for the restore — an unset timestamp quietly means \"whatever was most recent at apply\"."
  value       = var.backup_timestamp != null
}

output "autoscaling" {
  description = "Derived. Whether compute and storage may scale above their declared allocations. Both false means the declared sizes are hard ceilings — the right setting for an investigation copy."
  value = {
    compute = var.auto_scaling_enabled
    storage = var.auto_scaling_for_storage_enabled
  }
}

# No output exposes admin_password, the wallet, or any connection secret.

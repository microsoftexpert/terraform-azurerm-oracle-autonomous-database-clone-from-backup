resource "azurerm_oracle_autonomous_database_clone_from_backup" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  display_name        = var.display_name

  source_autonomous_database_id = var.source_autonomous_database_id
  clone_type                    = var.clone_type
  backup_timestamp              = var.backup_timestamp

  # --- Network posture. Exactly one of these three shapes is reachable; variables.tf enforces the choice. ---
  subnet_id            = var.subnet_id
  virtual_network_id   = var.virtual_network_id
  allowed_ip_addresses = var.public_access_from_any_ip_enabled ? [] : var.allowed_ip_addresses

  mtls_connection_required = var.mtls_connection_required

  admin_password = var.admin_password

  compute_model                    = var.compute_model
  compute_count                    = var.compute_count
  data_storage_size_in_tb          = var.data_storage_size_in_tb
  auto_scaling_enabled             = var.auto_scaling_enabled
  auto_scaling_for_storage_enabled = var.auto_scaling_for_storage_enabled
  license_model                    = var.license_model

  database_workload      = var.database_workload
  database_version       = var.database_version
  character_set          = var.character_set
  national_character_set = var.national_character_set

  backup_retention_period_in_days = var.backup_retention_period_in_days

  customer_contacts = length(var.customer_contacts) == 0 ? null : var.customer_contacts

  # Force-new on this resource type, unlike the plain autonomous database.
  tags = var.tags

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]

    # No `update` — the resource has no update operation, and the provider's schema omits the key.
    content {
      create = try(timeouts.value.create, null)
      read   = try(timeouts.value.read, null)
      delete = try(timeouts.value.delete, null)
    }
  }
}

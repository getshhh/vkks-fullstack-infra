output "mysql_info" {
  value = {
    note           = "MySQL instance must be created manually through VKCS web interface"
    instructions   = "Create DB instance in VKCS UI, attach mysql-secgroup, set network 10.5.5.0/24"
    after_creation = "Update ansible/group_vars/backend_servers.yml with MySQL IP address"
    database_name  = var.mysql_database_name
    username       = var.mysql_username
  }
}

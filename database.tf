# MySQL 8.0 Database Instance
# IMPORTANT: VKCS DB instance requires "Nics" parameter which is not supported
# by the Terraform provider vk-cs/vkcs version 0.13.0. MySQL instance must be 
# created manually through VKCS web interface.
#
# Instructions for manual creation:
# 1. Go to VKCS web interface -> Databases -> Create Instance
# 2. Select MySQL 8.0
# 3. Configure: 
#    - Flavor: use same as other VMs (467c1b72-a6a2-4375-9cca-078cdc5bfdde)
#    - Size: 20GB
#    - Volume type: ceph-ssd
#    - Availability zone: MS1
# 4. Network: Select ITHUB-zagariy-network, subnet: ITHUB-zagariy-subnet
# 5. Security Group: mysql-secgroup (already created)
# 6. After creation, get MySQL IP address and update:
#    - ansible/group_vars/backend_servers.yml: mysql_host = "<MySQL-IP>"
# 7. Create database and user manually:
#    CREATE DATABASE app_db CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
#    CREATE USER 'app_user'@'%' IDENTIFIED BY 'ChangeMe123!';
#    GRANT ALL PRIVILEGES ON app_db.* TO 'app_user'@'%';
#    FLUSH PRIVILEGES;

# MySQL resources are commented out until instance is created manually
# After manual creation, you can import it: terraform import vkcs_db_instance.mysql <instance-id>

# resource "vkcs_db_instance" "mysql" {
#   name        = "mysql-instance"
#   datastore {
#     type    = "mysql"
#     version = "8.0"
#   }
#   flavor_id    = var.mysql_flavor_id
#   size         = var.mysql_volume_size
#   volume_type  = "ceph-ssd"
#   availability_zone = "MS1"
# }

# resource "vkcs_db_database" "app_database" {
#   dbms_id = vkcs_db_instance.mysql.id
#   name    = var.mysql_database_name
#   charset = "utf8mb4"
#   collate = "utf8mb4_unicode_ci"
# }

# resource "vkcs_db_user" "app_user" {
#   dbms_id  = vkcs_db_instance.mysql.id
#   name     = var.mysql_username
#   password = var.mysql_password
#   databases = [vkcs_db_database.app_database.name]
# }

# Outputs for MySQL
output "mysql_info" {
  value = {
    note = "MySQL instance must be created manually through VKCS web interface"
    instructions = "See MYSQL_FIX.md for detailed instructions"
    after_creation = "Update ansible/group_vars/backend_servers.yml with MySQL IP address"
    database_name = var.mysql_database_name
    username = var.mysql_username
  }
}

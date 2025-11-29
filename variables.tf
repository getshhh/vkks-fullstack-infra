variable "ssh_public_key_path" {
  description = "Path to SSH public key"
  type        = string
  default     = "shh.pub"
}

variable "vkcs_auth_url" {
  description = "VKCS authentication URL"
  type        = string
  sensitive   = true
}

variable "vkcs_username" {
  description = "VKCS username"
  type        = string
  sensitive   = true
}

variable "vkcs_password" {
  description = "VKCS password"
  type        = string
  sensitive   = true
}

variable "vkcs_tenant_id" {
  description = "VKCS tenant ID"
  type        = string
  sensitive   = true
}

variable "vkcs_region" {
  description = "VKCS region"
  type        = string
  default     = "RegionOne"
}

# MySQL Database variables
variable "mysql_flavor_id" {
  description = "Flavor ID for MySQL instance"
  type        = string
  default     = "467c1b72-a6a2-4375-9cca-078cdc5bfdde"
}

variable "mysql_volume_size" {
  description = "Volume size for MySQL instance in GB"
  type        = number
  default     = 20
}

variable "mysql_database_name" {
  description = "Name of the application database"
  type        = string
  default     = "app_db"
}

variable "mysql_username" {
  description = "MySQL username for application"
  type        = string
  default     = "app_user"
}

variable "mysql_password" {
  description = "MySQL password for application user"
  type        = string
  sensitive   = true
}

# Availability zones for VMs
variable "haproxy_availability_zone" {
  description = "Availability zone for HAProxy instance"
  type        = string
  default     = "MS1"
}

variable "backend1_availability_zone" {
  description = "Availability zone for Backend 1 instance"
  type        = string
  default     = "MS1"
}

variable "backend2_availability_zone" {
  description = "Availability zone for Backend 2 instance"
  type        = string
  default     = "MS1"
}

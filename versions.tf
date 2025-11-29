terraform {
  required_version = ">= 1.0"

  required_providers {
    vkcs = {
      source  = "vk-cs/vkcs"
      version = "~> 0.4"
    }
  }
}

provider "vkcs" {
  auth_url    = var.vkcs_auth_url
  username    = var.vkcs_username
  password    = var.vkcs_password
  project_id   = var.vkcs_tenant_id
  region      = var.vkcs_region
}


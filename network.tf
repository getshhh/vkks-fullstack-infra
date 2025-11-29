resource "vkcs_networking_network" "terraform_network" {
  name = "ITHUB-zagariy-network"
}

resource "vkcs_networking_subnet" "terraform_subnet" {
  name       = "ITHUB-zagariy-subnet"
  network_id = vkcs_networking_network.terraform_network.id
  cidr       = "10.5.5.0/24"
  gateway_ip = "10.5.5.1"
}

data "vkcs_networking_network" "external_net" {
  name = "internet"
}

resource "vkcs_networking_router" "main_router" {
  name                = "ITHUB-zagariy-router"
  external_network_id = data.vkcs_networking_network.external_net.id
}

resource "vkcs_networking_router_interface" "router_interface" {
  router_id = vkcs_networking_router.main_router.id
  subnet_id = vkcs_networking_subnet.terraform_subnet.id
}

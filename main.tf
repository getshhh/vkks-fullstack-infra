data "vkcs_images_image" "compute" {
  visibility = "public"
  default    = true
  properties = {
    mcs_os_distro  = "ubuntu"
    mcs_os_version = "22.04"
  }
}

resource "vkcs_compute_keypair" "terraform_key" {
  name       = "terraform-keypair"
  public_key = file(var.ssh_public_key_path)
}

# HAProxy instance
resource "vkcs_compute_instance" "haproxy" {
  name               = "haproxy"
  image_id           = data.vkcs_images_image.compute.id
  flavor_id          = "467c1b72-a6a2-4375-9cca-078cdc5bfdde"
  security_group_ids = [vkcs_networking_secgroup.haproxy_sg.id]
  availability_zone  = var.haproxy_availability_zone
  key_pair           = vkcs_compute_keypair.terraform_key.name

  block_device {
    uuid                  = data.vkcs_images_image.compute.id
    source_type           = "image"
    destination_type      = "volume"
    volume_size           = 20
    volume_type           = "ceph-ssd"
    boot_index            = 0
    delete_on_termination = true
  }

  network {
    uuid        = vkcs_networking_network.terraform_network.id
    fixed_ip_v4 = "10.5.5.10"
  }

  user_data = <<-EOF
    #cloud-config
    users:
      - name: ubuntu
        sudo: ALL=(ALL) NOPASSWD:ALL
        ssh-authorized-keys:
          - ${file(var.ssh_public_key_path)}
    EOF

  depends_on = [vkcs_networking_router_interface.router_interface]
}

# Python Backend 1 instance
resource "vkcs_compute_instance" "python_backend1" {
  name               = "python-backend1"
  image_id           = data.vkcs_images_image.compute.id
  flavor_id          = "467c1b72-a6a2-4375-9cca-078cdc5bfdde"
  security_group_ids = [vkcs_networking_secgroup.backend_sg.id]
  availability_zone  = var.backend1_availability_zone
  key_pair           = vkcs_compute_keypair.terraform_key.name

  block_device {
    uuid                  = data.vkcs_images_image.compute.id
    source_type           = "image"
    destination_type      = "volume"
    volume_size           = 20
    volume_type           = "ceph-ssd"
    boot_index            = 0
    delete_on_termination = true
  }

  network {
    uuid        = vkcs_networking_network.terraform_network.id
    fixed_ip_v4 = "10.5.5.11"
  }

  user_data = <<-EOF
    #cloud-config
    users:
      - name: ubuntu
        sudo: ALL=(ALL) NOPASSWD:ALL
        ssh-authorized-keys:
          - ${file(var.ssh_public_key_path)}
    EOF

  depends_on = [vkcs_networking_router_interface.router_interface]
}

# Python Backend 2 instance
resource "vkcs_compute_instance" "python_backend2" {
  name               = "python-backend2"
  image_id           = data.vkcs_images_image.compute.id
  flavor_id          = "467c1b72-a6a2-4375-9cca-078cdc5bfdde"
  security_group_ids = [vkcs_networking_secgroup.backend_sg.id]
  availability_zone  = var.backend2_availability_zone
  key_pair           = vkcs_compute_keypair.terraform_key.name

  block_device {
    uuid                  = data.vkcs_images_image.compute.id
    source_type           = "image"
    destination_type      = "volume"
    volume_size           = 20
    volume_type           = "ceph-ssd"
    boot_index            = 0
    delete_on_termination = true
  }

  network {
    uuid        = vkcs_networking_network.terraform_network.id
    fixed_ip_v4 = "10.5.5.12"
  }

  user_data = <<-EOF
    #cloud-config
    users:
      - name: ubuntu
        sudo: ALL=(ALL) NOPASSWD:ALL
        ssh-authorized-keys:
          - ${file(var.ssh_public_key_path)}
    EOF

  depends_on = [vkcs_networking_router_interface.router_interface]
}

# Floating IP for HAProxy
resource "vkcs_networking_floatingip" "haproxy_fip" {
  pool = "internet"
}

resource "vkcs_compute_floatingip_associate" "haproxy_fip_assoc" {
  floating_ip = vkcs_networking_floatingip.haproxy_fip.address
  instance_id = vkcs_compute_instance.haproxy.id
}

# Floating IP for Backend 1
resource "vkcs_networking_floatingip" "backend1_fip" {
  pool = "internet"
}

resource "vkcs_compute_floatingip_associate" "backend1_fip_assoc" {
  floating_ip = vkcs_networking_floatingip.backend1_fip.address
  instance_id = vkcs_compute_instance.python_backend1.id
}

# Floating IP for Backend 2
resource "vkcs_networking_floatingip" "backend2_fip" {
  pool = "internet"
}

resource "vkcs_compute_floatingip_associate" "backend2_fip_assoc" {
  floating_ip = vkcs_networking_floatingip.backend2_fip.address
  instance_id = vkcs_compute_instance.python_backend2.id
}

# Outputs
output "haproxy_info" {
  value = {
    host_name   = vkcs_compute_instance.haproxy.name
    private_ip  = vkcs_compute_instance.haproxy.network[0].fixed_ip_v4
    public_ip   = vkcs_networking_floatingip.haproxy_fip.address
    ssh_command = "ssh -i ~/.ssh/id_rsa ubuntu@${vkcs_networking_floatingip.haproxy_fip.address}"
    zone        = var.haproxy_availability_zone
  }
}

output "python_backend1_info" {
  value = {
    host_name   = vkcs_compute_instance.python_backend1.name
    private_ip  = vkcs_compute_instance.python_backend1.network[0].fixed_ip_v4
    public_ip   = vkcs_networking_floatingip.backend1_fip.address
    ssh_command = "ssh -i ~/.ssh/id_rsa ubuntu@${vkcs_networking_floatingip.backend1_fip.address}"
    zone        = var.backend1_availability_zone
  }
}

output "python_backend2_info" {
  value = {
    host_name   = vkcs_compute_instance.python_backend2.name
    private_ip  = vkcs_compute_instance.python_backend2.network[0].fixed_ip_v4
    public_ip   = vkcs_networking_floatingip.backend2_fip.address
    ssh_command = "ssh -i ~/.ssh/id_rsa ubuntu@${vkcs_networking_floatingip.backend2_fip.address}"
    zone        = var.backend2_availability_zone
  }
}

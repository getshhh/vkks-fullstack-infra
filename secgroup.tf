
resource "vkcs_networking_secgroup" "haproxy_sg" {
  name = "haproxy-secgroup"
}
resource "vkcs_networking_secgroup_rule" "haproxy_ssh" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "haproxy_http" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 80
  port_range_max    = 80
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "haproxy_https" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 443
  port_range_max    = 443
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "haproxy_icmp_ingress" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "ingress"
  protocol          = "icmp"
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "vkcs_networking_secgroup_rule" "haproxy_icmp_egress" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "egress"
  protocol          = "icmp"
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "haproxy_to_backend" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "egress"
  protocol          = "tcp"
  port_range_min    = 8000
  port_range_max    = 8000
  remote_ip_prefix  = "10.5.5.0/24"
}
resource "vkcs_networking_secgroup_rule" "haproxy_dns_udp" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "egress"
  protocol          = "udp"
  port_range_min    = 53
  port_range_max    = 53
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "vkcs_networking_secgroup_rule" "haproxy_dns_tcp" {
  security_group_id = vkcs_networking_secgroup.haproxy_sg.id
  direction         = "egress"
  protocol          = "tcp"
  port_range_min    = 53
  port_range_max    = 53
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup" "backend_sg" {
  name = "backend-secgroup"
}
resource "vkcs_networking_secgroup_rule" "backend_ssh" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "backend_app_from_haproxy" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 8000
  port_range_max    = 8000
  remote_ip_prefix  = "10.5.5.10/32"
}
resource "vkcs_networking_secgroup_rule" "backend_icmp_ingress" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "ingress"
  protocol          = "icmp"
  remote_ip_prefix  = "10.5.5.0/24"
}

resource "vkcs_networking_secgroup_rule" "backend_icmp_egress" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "egress"
  protocol          = "icmp"
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "backend_dns_udp" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "egress"
  protocol          = "udp"
  port_range_min    = 53
  port_range_max    = 53
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "vkcs_networking_secgroup_rule" "backend_dns_tcp" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "egress"
  protocol          = "tcp"
  port_range_min    = 53
  port_range_max    = 53
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "backend_all_egress" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "egress"
  protocol          = "tcp"
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "vkcs_networking_secgroup_rule" "backend_all_egress_udp" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "egress"
  protocol          = "udp"
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "backend_to_mysql" {
  security_group_id = vkcs_networking_secgroup.backend_sg.id
  direction         = "egress"
  protocol          = "tcp"
  port_range_min    = 3306
  port_range_max    = 3306
  remote_ip_prefix  = "10.5.5.0/24"
}
resource "vkcs_networking_secgroup" "mysql_sg" {
  name = "mysql-secgroup"
}
resource "vkcs_networking_secgroup_rule" "mysql_from_backend1" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 3306
  port_range_max    = 3306
  remote_ip_prefix  = "10.5.5.11/32"
}

resource "vkcs_networking_secgroup_rule" "mysql_from_backend2" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "ingress"
  protocol          = "tcp"
  port_range_min    = 3306
  port_range_max    = 3306
  remote_ip_prefix  = "10.5.5.12/32"
}
resource "vkcs_networking_secgroup_rule" "mysql_icmp_ingress" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "ingress"
  protocol          = "icmp"
  remote_ip_prefix  = "10.5.5.0/24"
}

resource "vkcs_networking_secgroup_rule" "mysql_icmp_egress" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "egress"
  protocol          = "icmp"
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "mysql_dns_udp" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "egress"
  protocol          = "udp"
  port_range_min    = 53
  port_range_max    = 53
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "vkcs_networking_secgroup_rule" "mysql_dns_tcp" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "egress"
  protocol          = "tcp"
  port_range_min    = 53
  port_range_max    = 53
  remote_ip_prefix  = "0.0.0.0/0"
}
resource "vkcs_networking_secgroup_rule" "mysql_all_egress" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "egress"
  protocol          = "tcp"
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "vkcs_networking_secgroup_rule" "mysql_all_egress_udp" {
  security_group_id = vkcs_networking_secgroup.mysql_sg.id
  direction         = "egress"
  protocol          = "udp"
  remote_ip_prefix  = "0.0.0.0/0"
}

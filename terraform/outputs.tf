output "vpc_network_id" {
  value = yandex_vpc_network.vpc.id
}

output "public_subnet_id" {
  value = yandex_vpc_subnet.public.id
}

output "private_subnet_id" {
  value = yandex_vpc_subnet.private.id
}

output "private_subnet_b_id" {
  value = yandex_vpc_subnet.private_b.id
}

output "bastion_public_ip" {
  value = yandex_vpc_address.bastion_ip.external_ipv4_address[0].address
}

output "bastion_fqdn" {
  value = "bastion.ru-central1.internal"
}

output "web1_internal_ip" {
  value = yandex_compute_instance.web1.network_interface.0.ip_address
}

output "web2_internal_ip" {
  value = yandex_compute_instance.web2.network_interface.0.ip_address
}

output "alb_public_ip" {
  value = yandex_alb_load_balancer.web_alb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}

output "zabbix_public_ip" {
  value = yandex_vpc_address.zabbix_ip.external_ipv4_address[0].address
}

output "elastic_internal_ip" {
  value = yandex_compute_instance.elastic.network_interface.0.ip_address
}

output "kibana_public_ip" {
  value = yandex_compute_instance.kibana.network_interface.0.nat_ip_address
}


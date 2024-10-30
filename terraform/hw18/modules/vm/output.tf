output "ip_address" {
    value = yandex_compute_instance.vm.network_interface.0.ip_address
}

output "nat_ip_address" {
    value = yandex_compute_instance.vm.network_interface.0.nat_ip_address
}

output "ip_address2" {
    value = yandex_compute_instance.vm.network_interface.1.ip_address
}

output "nat_ip_address2" {
    value = yandex_compute_instance.vm.network_interface.1.nat_ip_address
}

output "name" {
    value = yandex_compute_instance.vm.name
}

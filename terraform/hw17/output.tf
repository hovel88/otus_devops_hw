output "bastion_instance_name" {
    description = "Имя бастионого хоста"
    value = yandex_compute_instance.bastion.name
}

output "bastion_ip_address" {
    description = "Внешний IP адрес бастионого хоста"
    value = yandex_compute_instance.bastion.network_interface.0.nat_ip_address
}

output "hidden_instance_name" {
    description = "Имя скрытого хоста"
    value = yandex_compute_instance.hidden.name
}

output "hidden_ip_address" {
    description = "Внутренний IP адрес скрытого хоста"
    value = yandex_compute_instance.hidden.network_interface.0.ip_address
}

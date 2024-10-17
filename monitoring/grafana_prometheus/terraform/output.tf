output "monitoring_host_name" {
    description = "Имя хоста мониторинга"
    value = yandex_compute_instance.monitoring.name
}

output "monitoring_ip_address" {
    description = "Внешний IP адрес хоста мониторинга"
    value = yandex_compute_instance.monitoring.network_interface.0.nat_ip_address
}

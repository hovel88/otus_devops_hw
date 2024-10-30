output "id" {
    description = "Идентификатор подсети"
    value       = yandex_vpc_subnet.subnetwork.id
}

output "name" {
    description = "Имя подсети"
    value       = yandex_vpc_subnet.subnetwork.name
}

output "zone_id" {
    description = "Идентификатор зоны доступности"
    value       = yandex_vpc_subnet.subnetwork.zone
}

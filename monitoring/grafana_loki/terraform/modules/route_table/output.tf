output "id" {
    description = "Идентификатор таблицы статической маршрутизации"
    value       = yandex_vpc_route_table.rt.id
}

output "name" {
    description = "Имя таблицы статической маршрутизации"
    value       = yandex_vpc_route_table.rt.name
}

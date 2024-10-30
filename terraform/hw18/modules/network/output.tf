output "id" {
    description = "ID сети"
    value       = yandex_vpc_network.network.id
}

output "name" {
    description = "Имя сети"
    value       = yandex_vpc_network.network.name
}

output "folder_id" {
    description = "ID облачного каталога"
    value       = yandex_vpc_network.network.folder_id
}

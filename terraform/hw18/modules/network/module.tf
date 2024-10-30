resource "yandex_vpc_network" "network" {
    description = var.description != "" ? var.description : null
    name        = var.name
}

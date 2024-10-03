resource "yandex_vpc_security_group" "sg" {
    description = var.description != "" ? var.description : null
    name        = var.name
    network_id  = var.network_id
}

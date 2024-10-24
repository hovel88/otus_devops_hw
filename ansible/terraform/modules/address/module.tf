resource "yandex_vpc_address" "address" {
    description = var.description != "" ? var.description : null
    name        = var.name
    external_ipv4_address {
        zone_id = var.zone_id
    }
}

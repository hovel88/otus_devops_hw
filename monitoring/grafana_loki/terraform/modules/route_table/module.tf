resource "yandex_vpc_route_table" "rt" {
    description = var.description != "" ? var.description : null
    name        = var.name
    network_id  = var.network_id

    dynamic "static_route" {
        for_each = { for v in var.routes : "${v.index}" => v }
        content {
            destination_prefix = lookup(static_route.value, "destination_prefix", null)
            next_hop_address   = lookup(static_route.value, "next_hop_address", null)
        }
    }
}

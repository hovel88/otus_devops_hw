resource "yandex_vpc_subnet" "subnetwork" {
    description     = var.description != "" ? var.description : null
    name            = var.name
    network_id      = var.network_id
    v4_cidr_blocks  = var.v4_cidr_blocks
    route_table_id  = var.route_table_id != "" ? var.route_table_id : null
}

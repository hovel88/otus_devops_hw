resource "yandex_dns_zone" "dns" {
    description      = var.description != "" ? var.description : null
    name             = var.name
    zone             = var.zone
    public           = var.public
    private_networks = var.networks
}

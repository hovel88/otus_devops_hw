resource "yandex_dns_recordset" "record" {
    zone_id = var.zone_id
    name    = var.name
    type    = var.type
    data    = var.data
    ttl     = 200
}

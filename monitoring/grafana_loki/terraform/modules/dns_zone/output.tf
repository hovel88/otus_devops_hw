output "id" {
    description = "ID зоны DNS"
    value       = yandex_dns_zone.dns.id
}

output "zone" {
    description = "Доменная зона"
    value       = yandex_dns_zone.dns.zone
}

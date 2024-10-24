output "id" {
    description = "Идентификатор сетевого балансировщика"
    value       = yandex_lb_network_load_balancer.nlb.id
}

output "name" {
    description = "Имя сетевого балансировщика"
    value       = yandex_lb_network_load_balancer.nlb.name
}

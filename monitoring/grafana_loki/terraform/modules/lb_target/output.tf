output "id" {
    description = "Идентификатор целевой группы машин сетевого балансировщика"
    value       = yandex_lb_target_group.lb_target.id
}

output "name" {
    description = "Имя целевой группы машин сетевого балансировщика"
    value       = yandex_lb_target_group.lb_target.name
}

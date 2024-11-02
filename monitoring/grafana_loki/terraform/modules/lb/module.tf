resource "yandex_lb_network_load_balancer" "nlb" {
    description = var.description != "" ? var.description : null
    name        = var.name
    type        = var.type

    dynamic "listener" {
        for_each = { for v in var.listeners : "${v.index}" => v }
        content {
            name        = listener.value.name
            port        = listener.value.port
            target_port = lookup(listener.value, "target_port", null)
            protocol    = lookup(listener.value, "protocol", null)
            external_address_spec {
                address = listener.value.external_address
            }
        }
    }

    attached_target_group {
        target_group_id = var.target_group_id
        healthcheck {
            name                = var.healthcheck_name
            timeout             = 1
            interval            = 2
            unhealthy_threshold = 2
            healthy_threshold   = 2
            http_options {
                port = var.healthcheck_http_port
                path = var.healthcheck_http_path
            }
        }
    }
}

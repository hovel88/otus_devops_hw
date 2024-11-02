resource "yandex_lb_target_group" "lb_target" {
    name = var.name
    dynamic "target" {
        for_each = { for v in var.targets : "${v.index}" => v }
        content {
            subnet_id = target.value.subnet_id
            address   = target.value.address
        }
    }
}

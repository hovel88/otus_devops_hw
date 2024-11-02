resource "yandex_vpc_security_group" "sg" {
    description = var.description != "" ? var.description : null
    name        = var.name
    network_id  = var.network_id

    dynamic "ingress" {
        for_each = { for v in var.ingress_rules : "${v.index}" => v }
        content {
            description       = lookup(ingress.value, "description", null)
            protocol          = ingress.value.protocol
            v4_cidr_blocks    = lookup(ingress.value, "v4_cidr_blocks", null)
            from_port         = lookup(ingress.value, "from_port", null)
            to_port           = lookup(ingress.value, "to_port", null)
            port              = lookup(ingress.value, "port", null)
            predefined_target = lookup(ingress.value, "predefined_target", null)
        }
    }

    dynamic "egress" {
        for_each = { for v in var.egress_rules : "${v.index}" => v }
        content {
            description       = lookup(egress.value, "description", null)
            protocol          = egress.value.protocol
            v4_cidr_blocks    = lookup(egress.value, "v4_cidr_blocks", null)
            from_port         = lookup(egress.value, "from_port", null)
            to_port           = lookup(egress.value, "to_port", null)
            port              = lookup(egress.value, "port", null)
            predefined_target = lookup(egress.value, "predefined_target", null)
        }
    }
}

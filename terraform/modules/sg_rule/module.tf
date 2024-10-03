resource "yandex_vpc_security_group_rule" "rule" {
    description             = var.description != "" ? var.description : null
    security_group_binding  = var.sg_binding
    direction               = var.rule_data.direction
    protocol                = var.rule_data.protocol
    v4_cidr_blocks          = var.rule_data.v4_cidr_blocks
    from_port               = var.rule_data.from_port
    to_port                 = var.rule_data.to_port
    port                    = var.rule_data.port
    predefined_target       = var.rule_data.predefined_target
}
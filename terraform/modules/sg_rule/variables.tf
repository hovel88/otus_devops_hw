variable "sg_binding" {
    description = "Идентификатор группы безопасности"
    type        = string
}

variable "rule_data" {
    description = <<EOT
        rule_data = {
            direction : "Входящий или исходящий трафик. Возможные значения: ingress или egress"
            protocol : "Протокол передачи трафика. Возможные значения: TCP, UDP, ICMP, ANY"
            v4_cidr_blocks : "Список CIDR и масок подсетей, откуда или куда будет поступать трафик"
            from_port : "Первый порт из диапазона портов для трафика"
            to_port : "Последний порт из диапазона портов для трафика"
            port : "Порт для трафика"
            predefined_target : "Предустановки. Возможные значения: self_security_group или loadbalancer_healthchecks"
        }
    EOT
    type = object({
        direction         = string
        protocol          = string
        v4_cidr_blocks    = optional(list(string))
        from_port         = optional(number)
        to_port           = optional(number)
        port              = optional(number)
        predefined_target = optional(string)
    })
}



variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

variable "network_id" {
    description = "ID сети, к которой принадлежит"
    type        = string
}

variable "ingress_rules" {
    description = <<EOT
        Список входящих правил
        rule_data = {
            description : "Описание"
            protocol : "Протокол передачи трафика. Возможные значения: TCP, UDP, ICMP, ANY"
            v4_cidr_blocks : "Список CIDR и масок подсетей, откуда или куда будет поступать трафик"
            from_port : "Первый порт из диапазона портов для трафика"
            to_port : "Последний порт из диапазона портов для трафика"
            port : "Порт для трафика"
            predefined_target : "Предустановки. Возможные значения: self_security_group или loadbalancer_healthchecks"
        }
    EOT
    type        = list(object({
        index             = number
        description       = optional(string)
        protocol          = string
        v4_cidr_blocks    = optional(list(string))
        from_port         = optional(number)
        to_port           = optional(number)
        port              = optional(number)
        predefined_target = optional(string)
    }))
}

variable "egress_rules" {
    description = <<EOT
        Список исходящих правил
        rule_data = {
            description : "Описание"
            protocol : "Протокол передачи трафика. Возможные значения: TCP, UDP, ICMP, ANY"
            v4_cidr_blocks : "Список CIDR и масок подсетей, откуда или куда будет поступать трафик"
            from_port : "Первый порт из диапазона портов для трафика"
            to_port : "Последний порт из диапазона портов для трафика"
            port : "Порт для трафика"
            predefined_target : "Предустановки. Возможные значения: self_security_group или loadbalancer_healthchecks"
        }
    EOT
    type        = list(object({
        index             = number
        description       = optional(string)
        protocol          = string
        v4_cidr_blocks    = optional(list(string))
        from_port         = optional(number)
        to_port           = optional(number)
        port              = optional(number)
        predefined_target = optional(string)
    }))
}



variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "name" {
    description = "Имя группы безопасности"
    type        = string
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

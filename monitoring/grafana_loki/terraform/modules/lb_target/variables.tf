variable "targets" {
    description = "Список машин для целевой группы"
    type        = list(object({
        index     = number
        subnet_id = string
        address   = string
    }))
}



variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "name" {
    description = "Имя целевой группы машин сетевого балансировщика"
    type        = string
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

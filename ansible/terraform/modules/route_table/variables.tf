variable "network_id" {
    description = "ID сети, к которой принадлежит"
    type        = string
}

variable "routes" {
    description = "Список статических маршрутов"
    type        = list(object({
        index              = number
        destination_prefix = optional(string)
        next_hop_address   = optional(string)
    }))
}



variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "name" {
    description = "Имя таблицы маршрутизации"
    type        = string
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

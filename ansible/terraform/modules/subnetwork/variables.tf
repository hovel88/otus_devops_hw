variable "network_id" {
    description = "ID сети, к которой принадлежит"
    type        = string
}

variable "v4_cidr_blocks" {
    description = "Список CIDR блоков"
    type        = list(string)
}

variable "route_table_id" {
    description = "ID статической таблицы маршрутизации"
    type        = string
    default     = ""
}



variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "name" {
    description = "Имя подсети"
    type        = string
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

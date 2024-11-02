variable "type" {
    description = "Тип DNS записи"
    type        = string
    default     = "A"
}

variable "zone_id" {
    description = "Идентификатор зоны, в которой будет находиться этот набор записей"
    type        = string
}

variable "data" {
    description = "Значение записи"
    type        = list(string)
}

variable "name" {
    description = "Доменное имя"
    type        = string
}



variable "env" {
    description = "Тип окружения"
    type        = string
}

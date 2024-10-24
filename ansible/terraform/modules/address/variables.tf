variable "zone_id" {
    description = "ID зоны видимости IP-адреса"
    type        = string
    default     = "ru-central1-a"
}



variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "name" {
    description = "Имя IP-адреса"
    type        = string
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

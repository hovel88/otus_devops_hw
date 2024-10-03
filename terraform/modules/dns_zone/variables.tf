variable "public" {
    description = "Видимость зоны: публичная или внутренняя зона"
    type        = bool
    default     = false
}

variable "zone" {
    description = "Доменная зона. Название зоны должно заканчиваться точкой"
    type        = string
    default     = "ru-central1.internal."
}

variable "networks" {
    description = "Сети с ресурсами, которым эта зона видна"
    type        = list(string)
}




variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "name" {
    description = "Имя DNS зоны"
    type        = string
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

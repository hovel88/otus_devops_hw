variable "network_id" {
    description = "ID сети, к которой принадлежит"
    type        = string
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

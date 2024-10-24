variable "type" {
    description = "Тип балансировщика нагрузки (external или internal)"
    type        = string
    default     = "external"
}

variable "listeners" {
    description = "Список обработчиков"
    type        = list(object({
        index            = number
        name             = string
        port             = number
        target_port      = optional(number)
        protocol         = optional(string)
        external_address = string
    }))
}

variable "target_group_id" {
    description = "ID целевой группы ВМ"
    type        = string
}

variable "healthcheck_name" {
    description = "Имя проверки жизнеспособности"
    type        = string
}

variable "healthcheck_http_path" {
    description = "Путь HTTP-запроса для проверки жизнеспособности"
    type        = string
    default     = "/"
}

variable "healthcheck_http_port" {
    description = "Порт HTTP-запроса для проверки жизнеспособности"
    type        = number
    default     = 80
}



variable "description" {
    description = "Описание"
    type        = string
    default     = ""
}

variable "name" {
    description = "Имя сетевого балансировщика"
    type        = string
}

variable "env" {
    description = "Тип окружения"
    type        = string
}

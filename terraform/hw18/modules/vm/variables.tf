variable "hostname" {
    description = "Hostname ВМ"
    type        = string
    default     = "host_vm"
}

variable "platform_id" {
    description = "ID платформы ВМ"
    type        = string
    default     = "standard-v3"
}

variable "preemptible" {
    description = "ВМ является прерваемой?"
    type        = bool
    default     = false
}

variable "cores" {
    description = "Количество ядер ЦПУ"
    type        = number
    default     = 2
}

variable "memory" {
    description = "Количество ГБ RAM"
    type        = number
    default     = 2
}

variable "core_fraction" {
    description = "Процент использования ЦПУ"
    type        = number
    default     = 20
}

variable "boot_image_id" {
    description = "ID загрузочного диска"
    type        = string
}

# variable "boot_disk_id" {
#     description = "ID загрузочного диска"
#     type        = string
# }

variable "meta_serial_port_enable" {
    description = "Включение последовательного порта"
    type        = number
    default     = 0
}

variable "meta_ssh_keys" {
    description = "Конфигурация ssh-keys"
    type        = string
}

variable "meta_user_data" {
    description = "Конфигурация cloud-init"
    type        = string
}

variable "interfaces" {
    description = "Список настроек сетевых интерфейсов ВМ"
    type        = list(object({
      index              = number
      subnet_id          = string
      security_group_ids = list(string)
      nat                = bool
      nat_ip_address     = optional(string)
      ip_address         = optional(string)
    }))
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

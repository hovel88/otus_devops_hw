variable "public_subnet_cidr_blocks" {
    description = "Список CIDR блоков для внешней сети"
    type        = list(string)
}

variable "private_subnet_cidr_blocks" {
    description = "Список CIDR блоков для внутренней сети"
    type        = list(string)
}



variable "bastion_host_hostname" {
    description = "Hostname бастионного хоста"
    type        = string
}

variable "bastion_host_private_ip" {
    description = "IP-адрес внутреннего интерфейса бастионного хоста"
    type        = string
}

variable "bastion_host_platform_id" {
    description = "ID платформы бастионного хоста"
    type        = string
}

variable "bastion_host_preemptible" {
    description = "ВМ бастионного хоста является прерываемой?"
    type        = bool
}

variable "bastion_host_cores" {
    description = "Количество ядер ЦПУ бастионного хоста"
    type        = number
}

variable "bastion_host_memory" {
    description = "Количество ГБ RAM бастионного хоста"
    type        = number
}

variable "bastion_host_core_fraction" {
    description = "Процент использования ЦПУ бастионного хоста"
    type        = number
}

variable "bastion_host_ssh_keys" {
    description = "Конфигурация ssh-keys бастионного хоста"
    type        = string
}

variable "bastion_host_user_data" {
    description = "Конфигурация cloud-init бастионного хоста"
    type        = string
}




variable "monitor_host_hostname" {
    description = "Hostname хоста монитора"
    type        = string
}

variable "monitor_host_private_ip" {
    description = "IP-адрес внутреннего интерфейса хоста монитора"
    type        = string
}

variable "monitor_host_platform_id" {
    description = "ID платформы хоста монитора"
    type        = string
}

variable "monitor_host_preemptible" {
    description = "ВМ хоста монитора является прерываемой?"
    type        = bool
}

variable "monitor_host_cores" {
    description = "Количество ядер ЦПУ хоста монитора"
    type        = number
}

variable "monitor_host_memory" {
    description = "Количество ГБ RAM хоста монитора"
    type        = number
}

variable "monitor_host_core_fraction" {
    description = "Процент использования ЦПУ хоста монитора"
    type        = number
}

variable "monitor_host_ssh_keys" {
    description = "Конфигурация ssh-keys хоста монитора"
    type        = string
}

variable "monitor_host_user_data" {
    description = "Конфигурация cloud-init хоста монитора"
    type        = string
}



variable "kuber_master_1_node_hostname" {
    description = "Hostname мастер-ноды Kubernetes"
    type        = string
}

variable "kuber_master_1_node_private_ip" {
    description = "IP-адрес внутреннего интерфейса мастер-ноды Kubernetes"
    type        = string
}

variable "kuber_master_1_node_platform_id" {
    description = "ID платформы мастер-ноды Kubernetes"
    type        = string
}

variable "kuber_master_1_node_preemptible" {
    description = "ВМ мастер-ноды Kubernetes является прерываемой?"
    type        = bool
}

variable "kuber_master_1_node_cores" {
    description = "Количество ядер ЦПУ мастер-ноды Kubernetes"
    type        = number
}

variable "kuber_master_1_node_memory" {
    description = "Количество ГБ RAM мастер-ноды Kubernetes"
    type        = number
}

variable "kuber_master_1_node_core_fraction" {
    description = "Процент использования ЦПУ мастер-ноды Kubernetes"
    type        = number
}

variable "kuber_master_1_node_ssh_keys" {
    description = "Конфигурация ssh-keys для внутреннией ВМ мастер-ноды Kubernetes"
    type        = string
}

variable "kuber_master_1_node_user_data" {
    description = "Конфигурация cloud-init для внутренних ВМ мастер-ноды Kubernetes"
    type        = string
}



variable "kuber_worker_1_node_hostname" {
    description = "Hostname воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_1_node_private_ip" {
    description = "IP-адрес внутреннего интерфейса воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_1_node_platform_id" {
    description = "ID платформы воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_1_node_preemptible" {
    description = "ВМ воркер-ноды Kubernetes является прерываемой?"
    type        = bool
}

variable "kuber_worker_1_node_cores" {
    description = "Количество ядер ЦПУ воркер-ноды Kubernetes"
    type        = number
}

variable "kuber_worker_1_node_memory" {
    description = "Количество ГБ RAM воркер-ноды Kubernetes"
    type        = number
}

variable "kuber_worker_1_node_core_fraction" {
    description = "Процент использования ЦПУ масворкертер-ноды Kubernetes"
    type        = number
}

variable "kuber_worker_1_node_ssh_keys" {
    description = "Конфигурация ssh-keys для внутреннией ВМ воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_1_node_user_data" {
    description = "Конфигурация cloud-init для внутренних ВМ воркер-ноды Kubernetes"
    type        = string
}



variable "kuber_worker_2_node_hostname" {
    description = "Hostname воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_2_node_private_ip" {
    description = "IP-адрес внутреннего интерфейса воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_2_node_platform_id" {
    description = "ID платформы воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_2_node_preemptible" {
    description = "ВМ воркер-ноды Kubernetes является прерываемой?"
    type        = bool
}

variable "kuber_worker_2_node_cores" {
    description = "Количество ядер ЦПУ воркер-ноды Kubernetes"
    type        = number
}

variable "kuber_worker_2_node_memory" {
    description = "Количество ГБ RAM воркер-ноды Kubernetes"
    type        = number
}

variable "kuber_worker_2_node_core_fraction" {
    description = "Процент использования ЦПУ масворкертер-ноды Kubernetes"
    type        = number
}

variable "kuber_worker_2_node_ssh_keys" {
    description = "Конфигурация ssh-keys для внутреннией ВМ воркер-ноды Kubernetes"
    type        = string
}

variable "kuber_worker_2_node_user_data" {
    description = "Конфигурация cloud-init для внутренних ВМ воркер-ноды Kubernetes"
    type        = string
}



variable "env" {
    description = "Тип окружения"
    type        = string
    default     = ""
}

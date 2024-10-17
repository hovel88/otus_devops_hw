variable "monitoring_ssh_keys" {}
variable "monitoring_user_data" {}

resource "yandex_vpc_network" "monitoring_net" {
    description = "Внутренняя сеть хоста для системы мониторинга"
    name        = "monitoring-net"
}

resource "yandex_vpc_subnet" "monitoring_subnet" {
    description     = "Сегмент подсети хоста для системы мониторинга"
    name            = "monitoring-subnet"
    network_id      = yandex_vpc_network.monitoring_net.id
    v4_cidr_blocks  = ["172.16.16.0/24"]
}

resource "yandex_vpc_security_group" "monitoring_sg" {
    description = "Группа безопасности внутренней подсети бастионного хоста"
    name        = "monitoring-sg"
    network_id  = yandex_vpc_network.monitoring_net.id

    ingress {
        protocol       = "ANY"
        from_port      = 0
        to_port        = 65535
        v4_cidr_blocks = ["0.0.0.0/0"]
    }

    egress {
        protocol       = "TCP"
        from_port      = 0
        to_port        = 65535
        v4_cidr_blocks = ["0.0.0.0/0"]
    }
}

resource "yandex_compute_instance" "monitoring" {
    description = "Хост для системы мониторинга"
    name        = "monitoring-host"
    platform_id = "standard-v3"

    hostname    = "monitoring-host"

    resources {
        cores         = 2
        memory        = 2
        core_fraction = 20
    }

    scheduling_policy {
        preemptible = true
    }

    boot_disk {
        initialize_params {
            image_id = "fd8j0uq7qcvtb65fbffl"
        }
    }

    network_interface {
        subnet_id           = yandex_vpc_subnet.monitoring_subnet.id
        security_group_ids  = [yandex_vpc_security_group.monitoring_sg.id]
        ipv4                = true
        ipv6                = false
        nat                 = true
    }

    metadata = {
        ssh-keys  = var.monitoring_ssh_keys
        user-data = var.monitoring_user_data
    }
}

resource "yandex_vpc_network" "bastion_int_net" {
    description = "Внутренняя сеть бастионного хоста"
    name        = "bastion-internal-net"
}

resource "yandex_vpc_subnet" "bastion_int_subnet" {
    description     = "Сегмент внутренней подсети бастионного хоста"
    name            = "bastion-internal-subnet"
    network_id      = yandex_vpc_network.bastion_int_net.id
    v4_cidr_blocks  = ["172.16.16.0/24"]
    zone            = local.zone
}

resource "yandex_vpc_security_group" "bastion_int_sg" {
    description = "Группа безопасности внутренней подсети бастионного хоста"
    name        = "bastion-internal-sg"
    network_id  = yandex_vpc_network.bastion_int_net.id

    ingress {
        description     = "Входящий SSH внутри группы"
        protocol        = "TCP"
        port            = 22
        v4_cidr_blocks  = ["172.16.16.254/32"]
    }

    egress {
        description         = "Исходящий SSH внутри группы"
        protocol            = "TCP"
        port                = 22
        predefined_target   = "self_security_group"
    }
}



resource "yandex_vpc_network" "bastion_ext_net" {
    description = "Внешняя сеть бастионного хоста"
    name        = "bastion-external-net"
}

resource "yandex_vpc_subnet" "bastion_ext_subnet" {
    description     = "Сегмент внешней подсети бастионного хоста"
    name            = "bastion-external-subnet"
    network_id      = yandex_vpc_network.bastion_ext_net.id
    v4_cidr_blocks  = ["172.16.17.0/28"]
    zone            = local.zone
}

resource "yandex_vpc_security_group" "bastion_ext_sg" {
    description = "Группа безопасности внешней подсети бастионного хоста"
    name        = "bastion-external-sg"
    network_id  = yandex_vpc_network.bastion_ext_net.id

    ingress {
        description     = "Входящий SSH до бастиона отовсюду"
        protocol        = "TCP"
        port            = 22
        v4_cidr_blocks  = ["0.0.0.0/0"]
    }
}



resource "yandex_vpc_address" "bastion_public_ip" {
    description = "Статический IP для доступа"
    name        = "bastion-public-ip"
    external_ipv4_address {
        zone_id = local.zone
    }
}



resource "yandex_compute_instance" "bastion" {
    description = "Бастионный хост"
    name        = "bastion-host"
    platform_id = "standard-v3"
    zone        = local.zone

    hostname    = "bastion-host"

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
            image_id = "fd8dsvobup2d3l2nuv1m"
        }
    }

    network_interface {
        subnet_id           = yandex_vpc_subnet.bastion_ext_subnet.id
        security_group_ids  = [yandex_vpc_security_group.bastion_ext_sg.id]
        ipv4                = true
        ipv6                = false
        nat                 = true
        nat_ip_address      = yandex_vpc_address.bastion_public_ip.external_ipv4_address[0].address
    }
    network_interface {
        subnet_id           = yandex_vpc_subnet.bastion_int_subnet.id
        security_group_ids  = [yandex_vpc_security_group.bastion_int_sg.id]
        ipv4                = true
        ipv6                = false
        nat                 = false
        ip_address          = "172.16.16.254"
    }

    metadata = {
        ssh-keys  = "bastion:${file("../bastion_host_key_empty_lachugin.pub")}"
        user-data = <<-EOF
        #cloud-config
        users:
        - name: bastion
          sudo: ALL=(ALL) NOPASSWD:ALL
          shell: /bin/bash
          ssh-authorized-keys:
          - ${file("../bastion_host_key_empty_lachugin.pub")}
        EOF
    }
}



resource "yandex_compute_instance" "hidden" {
    description = "Скрытый за бастионом хост"
    name        = "hidden-host"
    platform_id = "standard-v3"
    zone        = local.zone

    hostname    = "hidden-host"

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
        index               = 1
        subnet_id           = yandex_vpc_subnet.bastion_int_subnet.id
        security_group_ids  = [yandex_vpc_security_group.bastion_int_sg.id]
        ipv4                = true
        ipv6                = false
        nat                 = false
        ip_address          = ""
    }

    metadata = {
        ssh-keys  = "user:${file("../bastion_host_key_empty_lachugin.pub")}"
        user-data = <<-EOF
        #cloud-config
        users:
        - name: user
          sudo: ALL=(ALL) NOPASSWD:ALL
          shell: /bin/bash
          ssh-authorized-keys:
          - ${file("../bastion_host_key_empty_lachugin.pub")}
        EOF
    }
}

# -----------------------------------------------------------------------------
# -- внешняя и внутренняя подсеть и группы безопасности для доступа по SSH
# -----------------------------------------------------------------------------

module "bastion_ext_net" {
    source = "../modules/network"

    env         = var.env
    description = "${var.env}: Внешняя сеть бастионного хоста"
    name        = "${var.env}-bastion-external-net"
}

module "bastion_ext_subnet" {
    source = "../modules/subnetwork"

    env             = var.env
    description     = "${var.env}: Сегмент внешней подсети бастионного хоста"
    name            = "${var.env}-bastion-external-subnet"
    network_id      = "${module.bastion_ext_net.id}"
    v4_cidr_blocks  = var.public_subnet_cidr_blocks
}

module "bastion_ext_sg" {
    source = "../modules/sg"

    env             = var.env
    description     = "${var.env}: Группа безопасности внешней подсети бастионного хоста"
    name            = "${var.env}-bastion-external-sg"
    network_id      = "${module.bastion_ext_net.id}"
}

module "bastion_ext_sg_ingress_rule1" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Входящий SSH до бастиона отовсюду"
    sg_binding      = "${module.bastion_ext_sg.id}"
    rule_data       = {
        direction       = "ingress"
        protocol        = "TCP"
        port            = 22
        v4_cidr_blocks  = var.public_sg_ingress_cidr
    }
}

# --
# --

module "bastion_int_net" {
    source = "../modules/network"

    env         = var.env
    description = "${var.env}: Внутренняя сеть бастионного хоста"
    name        = "${var.env}-bastion-internal-net"
}

module "bastion_int_subnet" {
    source = "../modules/subnetwork"

    env             = var.env
    description     = "${var.env}: Сегмент внутренней подсети бастионного хоста"
    name            = "${var.env}-bastion-internal-subnet"
    network_id      = "${module.bastion_int_net.id}"
    v4_cidr_blocks  = var.private_subnet_cidr_blocks
}

module "bastion_int_sg" {
    source = "../modules/sg"

    env             = var.env
    description     = "${var.env}: Группа безопасности внутренней подсети бастионного хоста"
    name            = "${var.env}-bastion-internal-sg"
    network_id      = "${module.bastion_int_net.id}"
}

module "bastion_int_sg_ingress_rule1" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Входящий SSH внутри группы ВМ"
    sg_binding      = "${module.bastion_int_sg.id}"
    rule_data       = {
        direction       = "ingress"
        protocol        = "TCP"
        port            = 22
        v4_cidr_blocks  = var.private_sg_ingress_cidr
    }
}

module "bastion_int_sg_egress_rule1" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Исходящий SSH внутри группы ВМ"
    sg_binding      = "${module.bastion_int_sg.id}"
    rule_data       = {
        direction         = "egress"
        protocol          = "TCP"
        port              = 22
        predefined_target = "self_security_group"
    }
}

# -----------------------------------------------------------------------------
# -- Бастионный хост
# -- интерфейс 0: в сторону внешней сети, слушает только SSH
# -- интерфейс 1: в подсети внутренней сети, разрешена только SSH
# -----------------------------------------------------------------------------

module "bastion_host" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}:Бастионный хост"
    name            = "${var.env}-bastion-host"
    hostname        = var.bastion_host_hostname
    platform_id     = var.bastion_host_platform_id
    preemptible     = var.bastion_host_preemptible
    cores           = var.bastion_host_cores
    memory          = var.bastion_host_memory
    core_fraction   = var.bastion_host_core_fraction
    meta_ssh_keys   = var.bastion_host_ssh_keys
    meta_user_data  = var.bastion_host_user_data
    boot_image_id   = "fd8dsvobup2d3l2nuv1m"
    interfaces      = [
        {
            index               = 0
            subnet_id           = "${module.bastion_ext_subnet.id}"
            security_group_ids  = ["${module.bastion_ext_sg.id}"]
            nat                 = true
            nat_ip_address      = "${module.bastion_public_ip.address}"
        },
        {
            index               = 1
            subnet_id           = "${module.bastion_int_subnet.id}"
            security_group_ids  = ["${module.bastion_int_sg.id}"]
            nat                 = false
            ip_address          = var.bastion_host_private_ip
        }
    ]
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------

module "kuber_net" {
    source = "../modules/network"

    env         = var.env
    description = "${var.env}: Сеть кластера Kubernetes"
    name        = "${var.env}-kuber-net"
}

module "kuber_subnet" {
    source = "../modules/subnetwork"

    env             = var.env
    description     = "${var.env}: Сегмент подсети кластера Kubernetes"
    name            = "${var.env}-kuber-subnet"
    network_id      = "${module.kuber_net.id}"
    v4_cidr_blocks  = var.kuber_subnet_cidr_blocks
}

module "kuber_sg" {
    source = "../modules/sg"

    env             = var.env
    description     = "${var.env}: Группа безопасности подсети кластера Kubernetes"
    name            = "${var.env}-kuber-sg"
    network_id      = "${module.kuber_net.id}"
}

module "kuber_sg_ingress_rule1" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Весь входящий трафик к сервисам"
    sg_binding      = "${module.kuber_sg.id}"
    rule_data       = {
        direction       = "ingress"
        protocol        = "TCP"
        from_port       = 30000
        to_port         = 32767
        v4_cidr_blocks  = ["0.0.0.0/0"]
    }
}

module "kuber_sg_ingress_rule2" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Сетевой балансировщик нагрузки"
    sg_binding      = "${module.kuber_sg.id}"
    rule_data       = {
        direction         = "ingress"
        protocol          = "TCP"
        from_port         = 0
        to_port           = 65535
        predefined_target = "loadbalancer_healthchecks"
    }
}

module "kuber_sg_ingress_rule3" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Служебный трафик между мастером и узлами"
    sg_binding      = "${module.kuber_sg.id}"
    rule_data       = {
        direction         = "ingress"
        protocol          = "ANY"
        from_port         = 0
        to_port           = 65535
        predefined_target = "self_security_group"
    }
}

module "kuber_sg_ingress_rule4" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Трафик между pods"
    sg_binding      = "${module.kuber_sg.id}"
    rule_data       = {
        direction       = "ingress"
        protocol        = "ANY"
        from_port       = 0
        to_port         = 65535
        v4_cidr_blocks  = ["192.168.0.0/16"]
    }
}

module "kuber_sg_ingress_rule5" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Трафик между services"
    sg_binding      = "${module.kuber_sg.id}"
    rule_data       = {
        direction       = "ingress"
        protocol        = "ANY"
        from_port       = 0
        to_port         = 65535
        v4_cidr_blocks  = ["172.16.0.0/24"]
    }
}

module "kuber_sg_egress_rule1" {
    source = "../modules/sg_rule"

    env             = var.env
    description     = "${var.env}: Весь исходящий трафик от сервисов"
    sg_binding      = "${module.kuber_sg.id}"
    rule_data       = {
        direction       = "egress"
        protocol        = "ANY"
        from_port       = 0
        to_port         = 65535
        v4_cidr_blocks  = ["0.0.0.0/0"]
    }
}

# -----------------------------------------------------------------------------
# -- Kubernetes мастер-нода
# -- интерфейс 0: в сторону бастиона, группа безопасности с доступом по SSH
# -- интерфейс 1: в подсети кластера кубернетиса
# -----------------------------------------------------------------------------

module "kuber_master" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}:Мастер-нода Kubernetes"
    name            = "${var.env}-kuber-master"
    hostname        = var.kuber_master_node_hostname
    platform_id     = var.kuber_master_node_platform_id
    preemptible     = var.kuber_master_node_preemptible
    cores           = var.kuber_master_node_cores
    memory          = var.kuber_master_node_memory
    core_fraction   = var.kuber_master_node_core_fraction
    meta_ssh_keys   = var.kuber_master_node_ssh_keys
    meta_user_data  = var.kuber_master_node_user_data
    boot_image_id   = "fd8j0uq7qcvtb65fbffl"
    interfaces      = [
        {
            index               = 0
            subnet_id           = "${module.bastion_int_subnet.id}"
            security_group_ids  = ["${module.bastion_int_sg.id}"]
            nat                 = false
        },
        {
            index               = 1
            subnet_id           = "${module.kuber_subnet.id}"
            security_group_ids  = ["${module.kuber_sg.id}"]
            nat                 = false
            ip_address          = var.kuber_master_node_private_ip
        }
    ]
}

# -----------------------------------------------------------------------------
# -- Kubernetes воркер-нода 1
# -- интерфейс 0: в сторону бастиона, группа безопасности с доступом по SSH
# -- интерфейс 1: в подсети кластера кубернетиса
# -----------------------------------------------------------------------------

module "kuber_worker_1" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}:Воркер-нода Kubernetes"
    name            = "${var.env}-kuber-worker-1"
    hostname        = var.kuber_worker_1_node_hostname
    platform_id     = var.kuber_worker_1_node_platform_id
    preemptible     = var.kuber_worker_1_node_preemptible
    cores           = var.kuber_worker_1_node_cores
    memory          = var.kuber_worker_1_node_memory
    core_fraction   = var.kuber_worker_1_node_core_fraction
    meta_ssh_keys   = var.kuber_worker_1_node_ssh_keys
    meta_user_data  = var.kuber_worker_1_node_user_data
    boot_image_id   = "fd8j0uq7qcvtb65fbffl"
    interfaces      = [
        {
            index               = 0
            subnet_id           = "${module.bastion_int_subnet.id}"
            security_group_ids  = ["${module.bastion_int_sg.id}"]
            nat                 = false
        },
        {
            index               = 1
            subnet_id           = "${module.kuber_subnet.id}"
            security_group_ids  = ["${module.kuber_sg.id}"]
            nat                 = false
            ip_address          = var.kuber_worker_1_node_private_ip
        }
    ]
}

# -----------------------------------------------------------------------------
# -- Kubernetes воркер-нода 2
# -- интерфейс 0: в сторону бастиона, группа безопасности с доступом по SSH
# -- интерфейс 1: в подсети кластера кубернетиса
# -----------------------------------------------------------------------------

module "kuber_worker_2" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}:Воркер-нода Kubernetes"
    name            = "${var.env}-kuber-worker-2"
    hostname        = var.kuber_worker_2_node_hostname
    platform_id     = var.kuber_worker_2_node_platform_id
    preemptible     = var.kuber_worker_2_node_preemptible
    cores           = var.kuber_worker_2_node_cores
    memory          = var.kuber_worker_2_node_memory
    core_fraction   = var.kuber_worker_2_node_core_fraction
    meta_ssh_keys   = var.kuber_worker_2_node_ssh_keys
    meta_user_data  = var.kuber_worker_2_node_user_data
    boot_image_id   = "fd8j0uq7qcvtb65fbffl"
    interfaces      = [
        {
            index               = 0
            subnet_id           = "${module.bastion_int_subnet.id}"
            security_group_ids  = ["${module.bastion_int_sg.id}"]
            nat                 = false
        },
        {
            index               = 1
            subnet_id           = "${module.kuber_subnet.id}"
            security_group_ids  = ["${module.kuber_sg.id}"]
            nat                 = false
            ip_address          = var.kuber_worker_2_node_private_ip
        }
    ]
}

# -----------------------------------------------------------------------------
# -- Внутренняя DNS зона, запись типа А, указывает на IP-адрес мастер ноды
# -----------------------------------------------------------------------------

module "internal_dns" {
    source = "../modules/dns_zone"

    env         = var.env
    description = "${var.env}: Внутренняя DNS зона"
    name        = "${var.env}-dns"
    zone        = "ru-central1.internal."
    networks    = ["${module.kuber_net.id}"]
}

module "internal_dns_record" {
    source = "../modules/dns_record"

    env     = var.env
    zone_id = "${module.internal_dns.id}"
    name    = "${var.env}-kuber-cluster.${module.internal_dns.zone}"
    data    = ["${module.kuber_master.ip_address2}"]
}

# -----------------------------------------------------------------------------
# -- Два статических внешних IP-адреса, для бастионного хоста и балансировщика
# -----------------------------------------------------------------------------

module "bastion_public_ip" {
    source = "../modules/address"

    env         = var.env
    description = "${var.env}: Статический IP для доступа к бастионному хосту"
    name        = "${var.env}-bastion-public-ip"
    zone_id     = "${module.bastion_ext_subnet.zone_id}"
}

module "nlb_public_ip" {
    source = "../modules/address"

    env         = var.env
    description = "${var.env}: Статический IP для сетевого балансировщика"
    name        = "${var.env}-nlb-public-ip"
    zone_id     = "${module.kuber_subnet.zone_id}"
}

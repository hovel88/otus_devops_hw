# -----------------------------------------------------------------------------
# -- Статические внешние IP-адреса
# -----------------------------------------------------------------------------

module "nlb_kuber_public_ip" {
    source = "../modules/address"

    env         = var.env
    description = "${var.env}: Статический IP для сетевого балансировщика кластера"
    name        = "${var.env}-nlb-kuber-public-ip"
    zone_id     = "${module.infra_subnet.zone_id}"
}

module "nlb_monitor_public_ip" {
    source = "../modules/address"

    env         = var.env
    description = "${var.env}: Статический IP для сетевого балансировщика хоста монитора"
    name        = "${var.env}-nlb-monitor-public-ip"
    zone_id     = "${module.infra_subnet.zone_id}"
}

# -----------------------------------------------------------------------------
# -- Внешняя и внутренняя подсеть и группы безопасности разрешающие траффик
# -----------------------------------------------------------------------------

module "infra_net" {
    source = "../modules/network"

    env         = var.env
    description = "${var.env}: Сеть бастионного хоста"
    name        = "${var.env}-net"
}

module "ext_subnet" {
    source = "../modules/subnetwork"

    env             = var.env
    description     = "${var.env}: Сегмент внешней сети бастионного хоста"
    name            = "${var.env}-external-subnet"
    network_id      = "${module.infra_net.id}"
    v4_cidr_blocks  = var.public_subnet_cidr_blocks
}

module "infra_subnet" {
    source = "../modules/subnetwork"

    env             = var.env
    description     = "${var.env}: Сегмент сети для ВМ за бастионом с кластером Kubernetes"
    name            = "${var.env}-internal-subnet"
    network_id      = "${module.infra_net.id}"
    v4_cidr_blocks  = var.private_subnet_cidr_blocks
    route_table_id  = "${module.infra_route_table.id}"
}

module "infra_route_table" {
    source = "../modules/route_table"

    env         = var.env
    description = "${var.env}: Таблица маршрутизации для ВМ за бастионом"
    name        = "${var.env}-static-routes"
    network_id  = "${module.infra_net.id}"
    routes      = [
        {
            index              = 0
            destination_prefix = "0.0.0.0/0"
            next_hop_address   = "${module.bastion_host.ip_address}"
        }
    ]
}

module "infra_sg" {
    source = "../modules/sg"

    env             = var.env
    description     = "${var.env}: Группа безопасности"
    name            = "${var.env}-sg"
    network_id      = "${module.infra_net.id}"
    egress_rules    = [
        {
            index          = 0
            description    = "(infra) Весь исходящий"
            protocol       = "ANY"
            from_port      = 0
            to_port        = 65535
            v4_cidr_blocks = ["0.0.0.0/0"]
        }
    ]
    ingress_rules   = [
        {
            index          = 0
            description    = "(infra) Любой SSH"
            protocol       = "TCP"
            port           = 22
            v4_cidr_blocks = ["0.0.0.0/0"]
        },
        {
            index          = 1
            description    = "(infra) Входящий HTTP"
            protocol       = "TCP"
            port           = 80
            v4_cidr_blocks = ["0.0.0.0/0"]
        },
        {
            index          = 2
            description    = "(infra) Входящий HTTPS"
            protocol       = "TCP"
            port           = 443
            v4_cidr_blocks = ["0.0.0.0/0"]
        },
        {
            index          = 3
            description    = "(kuber) Входящий трафик к сервисам"
            protocol       = "TCP"
            from_port      = 30000
            to_port        = 32767
            v4_cidr_blocks = ["0.0.0.0/0"]
        },
        {
            index          = 4
            description    = "(kuber) Трафик между pods"
            protocol       = "ANY"
            from_port      = 0
            to_port        = 65535
            v4_cidr_blocks = ["192.168.0.0/16"]
        },
        {
            index          = 5
            description    = "(kuber) Трафик между services"
            protocol       = "ANY"
            from_port      = 0
            to_port        = 65535
            v4_cidr_blocks = ["172.16.0.0/24"]
        },
        {
            index             = 6
            description       = "(kuber) Сетевой балансировщик нагрузки"
            protocol          = "TCP"
            from_port         = 0
            to_port           = 65535
            predefined_target = "loadbalancer_healthchecks"
        },
        {
            index             = 7
            description       = "(kuber) Служебный трафик между мастером и узлами"
            protocol          = "ANY"
            from_port         = 0
            to_port           = 65535
            predefined_target = "self_security_group"
        },
        {
            index          = 8
            description    = "(monitor) Входящий трафик к Grafana"
            protocol       = "TCP"
            port           = 3000
            v4_cidr_blocks = ["0.0.0.0/0"]
        },
        {
            index          = 9
            description    = "(monitor) Входящий трафик к Prometheus"
            protocol       = "TCP"
            port           = 9090
            v4_cidr_blocks = ["0.0.0.0/0"]
        },
        {
            index          = 10
            description    = "(monitor) Входящий трафик к Alertmanager"
            protocol       = "TCP"
            port           = 9093
            v4_cidr_blocks = ["0.0.0.0/0"]
        },
        {
            index          = 11
            description    = "(monitor) Входящий трафик к Jeager"
            protocol       = "TCP"
            port           = 16686
            v4_cidr_blocks = ["0.0.0.0/0"]
        }
    ]
}

# -----------------------------------------------------------------------------
# -- 1. Бастионный хост
# -- 2. Kubernetes мастер-нода 1
# -- 3. Kubernetes воркер-нода 1
# -- 4. Kubernetes воркер-нода 2
# -- 5. Хост для мониторинга
# -----------------------------------------------------------------------------

module "bastion_host" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}: Бастионный хост"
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
            subnet_id           = "${module.ext_subnet.id}"
            security_group_ids  = ["${module.infra_sg.id}"]
            nat                 = true
        }
    ]
}

# --
# --

module "kuber_master_1" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}: Мастер-нода Kubernetes"
    name            = "${var.env}-kuber-master-1"
    hostname        = var.kuber_master_1_node_hostname
    platform_id     = var.kuber_master_1_node_platform_id
    preemptible     = var.kuber_master_1_node_preemptible
    cores           = var.kuber_master_1_node_cores
    memory          = var.kuber_master_1_node_memory
    core_fraction   = var.kuber_master_1_node_core_fraction
    meta_ssh_keys   = var.kuber_master_1_node_ssh_keys
    meta_user_data  = var.kuber_master_1_node_user_data
    boot_image_id   = "fd8j0uq7qcvtb65fbffl"
    interfaces      = [
        {
            index               = 0
            subnet_id           = "${module.infra_subnet.id}"
            security_group_ids  = ["${module.infra_sg.id}"]
            nat                 = false
            ip_address          = var.kuber_master_1_node_private_ip
        }
    ]
}

# --
# --

module "kuber_worker_1" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}: Воркер-нода Kubernetes"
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
            subnet_id           = "${module.infra_subnet.id}"
            security_group_ids  = ["${module.infra_sg.id}"]
            nat                 = false
            ip_address          = var.kuber_worker_1_node_private_ip
        }
    ]
}

# --
# --

module "kuber_worker_2" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}: Воркер-нода Kubernetes"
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
            subnet_id           = "${module.infra_subnet.id}"
            security_group_ids  = ["${module.infra_sg.id}"]
            nat                 = false
            ip_address          = var.kuber_worker_2_node_private_ip
        }
    ]
}

# --
# --

module "monitor_host" {
    source = "../modules/vm"

    env             = var.env
    description     = "${var.env}: Хост мониторинга"
    name            = "${var.env}-monitor-host"
    hostname        = var.monitor_host_hostname
    platform_id     = var.monitor_host_platform_id
    preemptible     = var.monitor_host_preemptible
    cores           = var.monitor_host_cores
    memory          = var.monitor_host_memory
    core_fraction   = var.monitor_host_core_fraction
    meta_ssh_keys   = var.monitor_host_ssh_keys
    meta_user_data  = var.monitor_host_user_data
    boot_image_id   = "fd8j0uq7qcvtb65fbffl"
    interfaces      = [
        {
            index               = 0
            subnet_id           = "${module.infra_subnet.id}"
            security_group_ids  = ["${module.infra_sg.id}"]
            nat                 = false
            ip_address          = var.monitor_host_private_ip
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
    networks    = ["${module.infra_net.id}"]
}

module "dns_kuber_record" {
    source = "../modules/dns_record"

    env     = var.env
    zone_id = "${module.internal_dns.id}"
    name    = "${var.env}-kuber-cluster.${module.internal_dns.zone}"
    data    = ["${module.kuber_master_1.ip_address}"]
}

module "dns_monitor_record" {
    source = "../modules/dns_record"

    env     = var.env
    zone_id = "${module.internal_dns.id}"
    name    = "${var.env}-monitor.${module.internal_dns.zone}"
    data    = ["${module.monitor_host.ip_address}"]
}

# -----------------------------------------------------------------------------
# -- Сетевой балансировщик нагрузки
# -----------------------------------------------------------------------------

module "nlb_kuber_group" {
    source = "../modules/lb_target"

    env     = var.env
    name    = "${var.env}-kuber-group"
    targets = [
        {
            index     = 0
            subnet_id = "${module.infra_subnet.id}"
            address   = "${module.kuber_worker_1.ip_address}"
        },
        {
            index     = 1
            subnet_id = "${module.infra_subnet.id}"
            address   = "${module.kuber_worker_2.ip_address}"
        }
    ]
}

module "nlb_kuber" {
    source = "../modules/lb"

    env                   = var.env
    description           = "${var.env}: Внешний сетевой балансировщик для кластера"
    name                  = "${var.env}-nlb-kuber"
    target_group_id       = "${module.nlb_kuber_group.id}"
    healthcheck_name      = "hc-kuber-http"
    healthcheck_http_path = "/healthz"
    healthcheck_http_port = 10256
    # ВАЖНО: 'target_port' надо устанавливать такие же и в ingress-nginx в кластер Kubernetes
    listeners             = [
        {
            index            = 0
            name             = "listener-80"
            port             = 80
            target_port      = 32080
            protocol         = "tcp"
            external_address = "${module.nlb_kuber_public_ip.address}"
        },
        {
            index            = 1
            name             = "listener-443"
            port             = 443
            target_port      = 32443
            protocol         = "tcp"
            external_address = "${module.nlb_kuber_public_ip.address}"
        }
    ]
}

module "nlb_monitor_group" {
    source = "../modules/lb_target"

    env     = var.env
    name    = "${var.env}-monitor-group"
    targets = [
        {
            index     = 0
            subnet_id = "${module.infra_subnet.id}"
            address   = "${module.monitor_host.ip_address}"
        }
    ]
}

module "nlb_monitor" {
    source = "../modules/lb"

    env                   = var.env
    description           = "${var.env}: Внешний сетевой балансировщик для хоста мониторинга"
    name                  = "${var.env}-nlb-monitor"
    target_group_id       = "${module.nlb_monitor_group.id}"
    healthcheck_name      = "hc-monitor-http"
    healthcheck_http_path = "/healthz"
    healthcheck_http_port = 3000
    listeners             = [
        {
            index            = 0
            name             = "listener-3000-grafana"
            port             = 3000
            target_port      = 3000
            protocol         = "tcp"
            external_address = "${module.nlb_monitor_public_ip.address}"
        },
        {
            index            = 1
            name             = "listener-9090-prometheus"
            port             = 9090
            target_port      = 9090
            protocol         = "tcp"
            external_address = "${module.nlb_monitor_public_ip.address}"
        },
        {
            index            = 2
            name             = "listener-9093-alertmanager"
            port             = 9093
            target_port      = 9093
            protocol         = "tcp"
            external_address = "${module.nlb_monitor_public_ip.address}"
        },
        {
            index            = 3
            name             = "listener-16686-jeager"
            port             = 16686
            target_port      = 16686
            protocol         = "tcp"
            external_address = "${module.nlb_monitor_public_ip.address}"
        }
    ]
}

# -----------------------------------------------------------------------------
# -- Формируем динамический инвентарь для будущей настройки через Ansible
# -----------------------------------------------------------------------------

resource "local_file" "hosts_ini" {
    filename = "../../../dynamic-inventory/${var.env}"
    content  = templatefile("../../../dynamic-inventory.tmpl",
        {
            env              = "${var.env}"
            nlb_name         = "${module.nlb_kuber.name}"
            nlb_wan_addr     = "${module.nlb_kuber_public_ip.address}"
            bastion_name     = "${module.bastion_host.name}"
            bastion_wan_addr = "${module.bastion_host.nat_ip_address}"
            monitor_name     = "${module.monitor_host.name}"
            monitor_ip       = "${module.monitor_host.ip_address}"
            master_0_name    = "${module.kuber_master_1.name}"
            master_0_ip      = "${module.kuber_master_1.ip_address}"
            worker_1_name    = "${module.kuber_worker_1.name}"
            worker_1_ip      = "${module.kuber_worker_1.ip_address}"
            worker_2_name    = "${module.kuber_worker_2.name}"
            worker_2_ip      = "${module.kuber_worker_2.ip_address}"
        }
    )
}

resource "local_file" "resource_urls_ini" {
    filename = "../../../resource-urls.${var.env}"
    content  = templatefile("../../../resource-urls.tmpl",
        {
            monitor_grafana_url      = "http://${module.nlb_monitor_public_ip.address}.nip.io:3000/"
            monitor_alertmanager_url = "http://${module.nlb_monitor_public_ip.address}.nip.io:9093/"
            monitor_prometheus_url   = "http://${module.nlb_monitor_public_ip.address}.nip.io:9090/"
            monitor_jeager_url       = "http://${module.nlb_monitor_public_ip.address}.nip.io:16686/"
            kubernetes_dashboard_url = "https://dashboard.${module.nlb_kuber_public_ip.address}.nip.io/"
            routetasker_url          = "https://routetasker.${module.nlb_kuber_public_ip.address}.nip.io/"
        }
    )
}

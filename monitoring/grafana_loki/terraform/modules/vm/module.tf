resource "yandex_compute_instance" "vm" {
    description = var.description != "" ? var.description : null
    name        = var.name
    platform_id = var.platform_id
    hostname    = var.hostname

    allow_stopping_for_update = true

    scheduling_policy {
        preemptible = var.preemptible
    }

    resources {
        cores         = var.cores
        memory        = var.memory
        core_fraction = var.core_fraction
    }

    metadata = {
        serial-port-enable = var.meta_serial_port_enable
        ssh-keys           = var.meta_ssh_keys
        user-data          = var.meta_user_data
    }

    boot_disk {
        initialize_params {
            image_id = var.boot_image_id
        }
    }

    dynamic "network_interface" {
        for_each = { for v in var.interfaces : "${v.index}" => v }
        content {
            ipv4               = true
            ipv6               = false
            subnet_id          = network_interface.value.subnet_id
            security_group_ids = network_interface.value.security_group_ids
            nat                = network_interface.value.nat
            nat_ip_address     = lookup(network_interface.value, "nat_ip_address", null)
            ip_address         = lookup(network_interface.value, "ip_address", null)
        }
    }
}

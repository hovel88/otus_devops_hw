module "infra_production" {
    source = "../../infra"

    env                                 = "production"

    public_subnet_cidr_blocks           = ["10.0.0.0/24"]
    private_subnet_cidr_blocks          = ["10.20.30.0/24"]

    bastion_host_hostname               = "bastion-host"
    bastion_host_private_ip             = "10.20.30.5"
    bastion_host_preemptible            = true
    bastion_host_platform_id            = "standard-v3"
    bastion_host_cores                  = 2
    bastion_host_memory                 = 2
    bastion_host_core_fraction          = 20
    bastion_host_ssh_keys               = var.bastion_ssh_keys
    bastion_host_user_data              = var.bastion_user_data

    monitor_host_hostname               = "monitor-host"
    monitor_host_private_ip             = "10.20.30.10"
    monitor_host_preemptible            = true
    monitor_host_platform_id            = "standard-v3"
    monitor_host_cores                  = 2
    monitor_host_memory                 = 2
    monitor_host_core_fraction          = 20
    monitor_host_ssh_keys               = var.monitor_ssh_keys
    monitor_host_user_data              = var.monitor_user_data

    kuber_master_1_node_hostname        = "kuber-master-1"
    kuber_master_1_node_private_ip      = "10.20.30.40"
    kuber_master_1_node_preemptible     = true
    kuber_master_1_node_platform_id     = "standard-v3"
    kuber_master_1_node_cores           = 2
    kuber_master_1_node_memory          = 2
    kuber_master_1_node_core_fraction   = 20
    kuber_master_1_node_ssh_keys        = var.hidden_ssh_keys
    kuber_master_1_node_user_data       = var.hidden_user_data

    kuber_worker_1_node_hostname        = "kuber-worker-1"
    kuber_worker_1_node_private_ip      = "10.20.30.101"
    kuber_worker_1_node_preemptible     = true
    kuber_worker_1_node_platform_id     = "standard-v3"
    kuber_worker_1_node_cores           = 2
    kuber_worker_1_node_memory          = 2
    kuber_worker_1_node_core_fraction   = 20
    kuber_worker_1_node_ssh_keys        = var.hidden_ssh_keys
    kuber_worker_1_node_user_data       = var.hidden_user_data

    kuber_worker_2_node_hostname        = "kuber-worker-2"
    kuber_worker_2_node_private_ip      = "10.20.30.102"
    kuber_worker_2_node_preemptible     = true
    kuber_worker_2_node_platform_id     = "standard-v3"
    kuber_worker_2_node_cores           = 2
    kuber_worker_2_node_memory          = 2
    kuber_worker_2_node_core_fraction   = 20
    kuber_worker_2_node_ssh_keys        = var.hidden_ssh_keys
    kuber_worker_2_node_user_data       = var.hidden_user_data
}

variable "bastion_ssh_keys" {}
variable "bastion_user_data" {}
variable "monitor_ssh_keys" {}
variable "monitor_user_data" {}
variable "hidden_ssh_keys" {}
variable "hidden_user_data" {}

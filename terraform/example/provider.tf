terraform {
    required_providers {
        yandex = {
            source  = "yandex-cloud/yandex"
            version = "0.127.0"
        }
    }
    required_version = ">= 0.13"
}

provider "yandex" {
    service_account_key_file = "../terraform-acc-key.json"

    cloud_id  = local.cloud_id
    folder_id = local.folder_id
    zone      = local.zone
}

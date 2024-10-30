terraform {
    backend "s3" {
        endpoints = {
            s3 = "https://storage.yandexcloud.net"
        }
        region  = "ru-central1"
        bucket  = "routetasker-terraform"
        key     = "production.tfstate"

        skip_region_validation      = true
        skip_credentials_validation = true
        skip_requesting_account_id  = true
        skip_s3_checksum            = true
    }
}

# provider "yandex" {
#     #
#     # !!! Только один из "token" или "service_account_key_file" должен быть определен
#     #
#     token                       = "auth_token_here"                     # (Optional) This can also be specified using environment variable YC_TOKEN.
#     service_account_key_file    = "path_to_service_account_key_file"    # (Optional) This can also be specified using environment variable YC_SERVICE_ACCOUNT_KEY_FILE.
#
#     cloud_id                    = "cloud_id_here"                       # (Optional) This can also be specified using environment variable YC_CLOUD_ID.
#     folder_id                   = "folder_id_here"                      # (Required) This can also be specified using environment variable YC_FOLDER_ID.
#     zone                        = "ru-central1-a"                       # (Optional) This can also be specified using environment variable YC_ZONE.
# }

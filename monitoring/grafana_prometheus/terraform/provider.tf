terraform {
    required_providers {
        yandex = {
            source  = "yandex-cloud/yandex"
            version = "0.127.0"
        }
    }
    required_version = ">= 0.13"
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

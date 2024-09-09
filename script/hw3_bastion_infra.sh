#!/bin/bash
# set -x

CMD_RESULT_FILE="./cmd_result"
SSH_PUB_FILE="./bastion_host_key_lachugin.pub"

YC_FOLDER="b1g3ilj0grh6j4fqspk2"
YC_ZONE="ru-central1-d"

YC_INTERNAL_NET_NAME="bastion-internal-net"
YC_INTERNAL_SUBNET_NAME="bastion-internal-subnet"
YC_INTERNAL_SEC_GROUP_NAME="bastion-internal-sg"

YC_EXTERNAL_NET_NAME="bastion-external-net"
YC_EXTERNAL_SUBNET_NAME="bastion-external-subnet"
YC_EXTERNAL_SEC_GROUP_NAME="bastion-external-sg"

YC_BASTION_HOST_NAME="bastion-host"
YC_HIDDEN_HOST_NAME="hidden-host"

echo "Параметры:"
echo "YC_FOLDER                  = $YC_FOLDER"
echo "YC_ZONE                    = $YC_ZONE"
echo "YC_INTERNAL_NET_NAME       = $YC_INTERNAL_NET_NAME"
echo "YC_INTERNAL_SUBNET_NAME    = $YC_INTERNAL_SUBNET_NAME"
echo "YC_INTERNAL_SEC_GROUP_NAME = $YC_INTERNAL_SEC_GROUP_NAME"
echo "YC_EXTERNAL_NET_NAME       = $YC_EXTERNAL_NET_NAME"
echo "YC_EXTERNAL_SUBNET_NAME    = $YC_EXTERNAL_SUBNET_NAME"
echo "YC_EXTERNAL_SEC_GROUP_NAME = $YC_EXTERNAL_SEC_GROUP_NAME"

cmd_result() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd_rv=''
    $($2 &> $CMD_RESULT_FILE)
    test=$(grep 'ERROR:' "$CMD_RESULT_FILE")
    if [ -z "$test" ]
    then
        test=$(grep 'done (' "$CMD_RESULT_FILE")
        if [ -z "$test" ]
        then
            cmd_rv=$(jq -r '.id' "$CMD_RESULT_FILE")
        else
            # пропустить строку вида "...1s...6s...11s...16s...22s...27s...33s...38s...43s...48s...done (51s)"
            cmd_rv=$(tail -n +2 "$CMD_RESULT_FILE" | jq -r '.id')
        fi
    else
        cmd_rv="-"
    fi
    # echo "cmd='$2'"
    # echo "cmd_rv='$cmd_rv'"
    eval $1='$cmd_rv'
}

#################################################
# функции для формирования сегмента ВНУТРЕННЕЙ сети бастиона
# - создаем network
# - создаем subnet (пулл адресов 172.16.16.0/24)
# - создаем security-group

exist_internal_net() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc network get $YC_INTERNAL_NET_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_internal_net_id='$exist_id'"
    eval $1='$exist_id'
}

create_internal_net() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc network create $YC_INTERNAL_NET_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    exist_internal_net id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
    fi
    # echo "internal_net_id=$id"
    eval $1='$id'
}



exist_internal_subnet() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc subnet get $YC_INTERNAL_SUBNET_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_internal_subnet_id='$exist_id'"
    eval $1='$exist_id'
}

create_internal_subnet() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }
    [ $2 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc subnet create $YC_INTERNAL_SUBNET_NAME \
    --format json \
    --folder-id $YC_FOLDER \
    --network-id $2 \
    --zone $YC_ZONE \
    --range 172.16.16.0/24"

    exist_internal_subnet id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
    fi
    # echo "internal_subnet_id=$id"
    eval $1='$id'
}



exist_internal_sgroup() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc security-group get $YC_INTERNAL_SEC_GROUP_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_internal_sgroup_id='$exist_id'"
    eval $1='$exist_id'
}

create_internal_sgroup() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }
    [ $2 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc security-group create $YC_INTERNAL_SEC_GROUP_NAME \
    --format json \
    --folder-id $YC_FOLDER \
    --network-id $2 \
    --rule direction=ingress,port=22,protocol=tcp,v4-cidrs=[172.16.16.254/32] \
    --rule direction=egress,port=22,protocol=tcp,predefined=self_security_group"

    exist_internal_sgroup id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
    fi
    # echo "internal_sgroup_id=$id"
    eval $1='$id'
}



#################################################
# функции для формирования сегмента ВНЕШНЕЙ сети бастиона
# - создаем network
# - создаем subnet (пулл адресов 172.16.17.0/28)
# - создаем security-group

exist_external_net() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc network get $YC_EXTERNAL_NET_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_external_net_id='$exist_id'"
    eval $1='$exist_id'
}

create_external_net() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc network create $YC_EXTERNAL_NET_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    exist_external_net id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
    fi
    # echo "external_net_id=$id"
    eval $1='$id'
}



exist_external_subnet() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc subnet get $YC_EXTERNAL_SUBNET_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_external_subnet_id='$exist_id'"
    eval $1='$exist_id'
}

create_external_subnet() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }
    [ $2 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc subnet create $YC_EXTERNAL_SUBNET_NAME \
    --format json \
    --folder-id $YC_FOLDER \
    --network-id $2 \
    --zone $YC_ZONE \
    --range 172.16.17.0/28"

    exist_external_subnet id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
    fi
    # echo "external_subnet_id=$id"
    eval $1='$id'
}



exist_external_sgroup() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc security-group get $YC_EXTERNAL_SEC_GROUP_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_external_sgroup_id='$exist_id'"
    eval $1='$exist_id'
}

create_external_sgroup() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }
    [ $2 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc vpc security-group create $YC_EXTERNAL_SEC_GROUP_NAME \
    --format json \
    --folder-id $YC_FOLDER \
    --network-id $2 \
    --rule direction=ingress,port=22,protocol=tcp,v4-cidrs=[0.0.0.0/0]"

    exist_external_sgroup id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
    fi
    # echo "external_sgroup_id=$id"
    eval $1='$id'
}


#################################################
# функции для создания виртуальных машин

exist_bastion_host_vm() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc compute instance get $YC_BASTION_HOST_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_bastion_host_vm_id='$exist_id'"
    eval $1='$exist_id'
}

create_bastion_host_vm() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }
    [ $2 ] || { echo "Wrong usage"; exit 1; }
    [ $3 ] || { echo "Wrong usage"; exit 1; }
    [ $4 ] || { echo "Wrong usage"; exit 1; }
    [ $5 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc compute instance create $YC_BASTION_HOST_NAME \
    --format json \
    --folder-id $YC_FOLDER \
    --zone $YC_ZONE \
    --ssh-key $SSH_PUB_FILE \
    --hostname $YC_BASTION_HOST_NAME \
    --platform standard-v3 \
    --memory 2GB \
    --cores 2 \
    --core-fraction 20 \
    --create-boot-disk image-folder-id=standard-images,image-id=fd8dsvobup2d3l2nuv1m \
    --network-interface subnet-id=$2,security-group-ids=$3,nat-ip-version=ipv4,nat-address=84.201.146.204 \
    --network-interface subnet-id=$4,security-group-ids=$5,nat-ip-version=ipv4,ipv4-address=172.16.16.254"

    exist_bastion_host_vm id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
        if [ $id != "-" ]
        then
            local remove_ip_cmd="yc compute instance remove-one-to-one-nat \
            --format json \
            --id=$id \
            --network-interface-index=1"
            cmd_result rem_id "${remove_ip_cmd}"
        fi
    fi
    # echo "bastion_host_vm_id=$id"
    eval $1='$id'
}



exist_hidden_host_vm() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc compute instance get $YC_HIDDEN_HOST_NAME \
    --format json \
    --folder-id $YC_FOLDER"

    cmd_result exist_id "${cmd}"
    # echo "exist_hidden_host_vm_id='$exist_id'"
    eval $1='$exist_id'
}

create_hidden_host_vm() {
    [ $1 ] || { echo "Wrong usage"; exit 1; }
    [ $2 ] || { echo "Wrong usage"; exit 1; }
    [ $3 ] || { echo "Wrong usage"; exit 1; }

    local cmd="yc compute instance create $YC_HIDDEN_HOST_NAME \
    --format json \
    --folder-id $YC_FOLDER \
    --zone $YC_ZONE \
    --ssh-key $SSH_PUB_FILE \
    --hostname $YC_HIDDEN_HOST_NAME \
    --platform standard-v3 \
    --memory 2GB \
    --cores 2 \
    --core-fraction 20 \
    --create-boot-disk image-folder-id=standard-images,image-id=fd8j0uq7qcvtb65fbffl \
    --network-interface subnet-id=$2,security-group-ids=$3,nat-ip-version=ipv4,ipv4-address=auto"

    exist_hidden_host_vm id
    if [ $id = "-" ]
    then
        cmd_result id "${cmd}"
        if [ $id != "-" ]
        then
            local remove_ip_cmd="yc compute instance remove-one-to-one-nat \
            --format json \
            --id=$id \
            --network-interface-index=0"
            cmd_result rem_id "${remove_ip_cmd}"
        fi
    fi
    # echo "hidden_host_vm_id=$id"
    eval $1='$id'
}



echo "--- формируем сегмент ВНУТРЕННЕЙ сети бастиона..."
create_internal_net internal_net_id
create_internal_subnet internal_subnet_id "${internal_net_id}"
create_internal_sgroup internal_sgroup_id "${internal_net_id}"
echo "internal_net_id    = $internal_net_id"
echo "internal_subnet_id = $internal_subnet_id"
echo "internal_sgroup_id = $internal_sgroup_id"

echo "--- формируем сегмент ВНЕШНЕЙ сети бастиона..."
create_external_net external_net_id
create_external_subnet external_subnet_id "${external_net_id}"
create_external_sgroup external_sgroup_id "${external_net_id}"
echo "external_net_id    = $external_net_id"
echo "external_subnet_id = $external_subnet_id"
echo "external_sgroup_id = $external_sgroup_id"

echo "--- запускаем ВМ бастиона и рабочего хоста..."
create_bastion_host_vm bastion_host_id "${external_subnet_id}" "${external_sgroup_id}" "${internal_subnet_id}" "${internal_sgroup_id}"
create_hidden_host_vm hidden_host_id "${internal_subnet_id}" "${internal_sgroup_id}"
echo "bastion_host_id = $bastion_host_id"
echo "hidden_host_id  = $hidden_host_id"

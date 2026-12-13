#!/usr/bin/env bash
set -euo pipefail
umask 077
for app in yc terraform curl zip ssh-keygen python3; do
  command -v "$app" >/dev/null || { echo "Не установлен $app"; exit 1; }
done
mkdir -p ~/.ssh
if [[ ! -f ~/.ssh/hw4 ]]; then ssh-keygen -t ed25519 -f ~/.ssh/hw4 -C hw4; fi
if [[ ! -f terraform.tfvars ]]; then
  folder=$(yc config get folder-id)
  [[ $folder =~ ^[a-z0-9]{20}$ ]] || { echo "Проверь каталог yc"; exit 1; }
  ip=$(curl -4fsS --max-time 10 https://api.ipify.org)
  python3 -c 'import ipaddress,sys; ipaddress.IPv4Address(sys.argv[1])' "$ip"
  printf 'folder_id = "%s"\nadmin_cidr = "%s/32"\n' "$folder" "$ip" >terraform.tfvars
fi
cat terraform.tfvars
zip -q api.zip api.py requirements.txt
python3 -m unittest
export TF_CLI_CONFIG_FILE="$PWD/mirror.tfrc"
terraform init
terraform validate
terraform plan

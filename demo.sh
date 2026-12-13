#!/usr/bin/env bash
set -euo pipefail
lb=$(terraform output -raw lb)
jump=$(terraform output -raw jump)
web=$(terraform output -raw web1)
key="$HOME/.ssh/hw4"
via_jump() {
 ssh -i "$key" -o "ProxyCommand=ssh -i $key -W %h:%p ubuntu@$jump" "ubuntu@$1" "${@:2}"
}
requests() {
 for i in {1..16}; do curl --max-time 8 -fsS "http://$lb/"; done
}
case "${1:-}" in
 check)
 date -Is
 via_jump "$web" 'hostname; ip -brief address'
 requests
 for ip in "$web" "$(terraform output -raw web2)"; do
   echo "jump -> $ip:8080"
   ssh -i "$key" "ubuntu@$jump" "curl --connect-timeout 4 -v http://$ip:8080/" && {
     echo "Ошибка: прямое соединение удалось"; exit 1;
   } || { code=$?; [[ $code == 28 ]] || exit "$code"; }
 done
 ;;
 failover)
 trap 'via_jump "$web" sudo systemctl start web' EXIT
 via_jump "$web" sudo systemctl stop web
 date -Is
 sleep 25
 requests
 ;;
 logs) via_jump "${2:?Укажи внутренний IP worker}" sudo journalctl -u worker -n 12 -f ;;
 load|one|crash)
 count=1; delay=5
 if [[ $1 == load ]]; then count=48; delay=20; fi
 if [[ $1 == crash ]]; then delay=90; fi
 for ((i=1;i<=count;i++)); do
   reply=$(curl -fsS --max-time 35 -H 'Content-Type: application/json' -d "{\"n\":$i,\"seconds\":$delay}" "http://$lb/tasks")
   echo "$(date -Is) $reply" | tee -a submitted.log
 done
 ;;
 *) echo "bash demo.sh check | failover | one | load | logs IP | crash"; exit 1 ;;
esac

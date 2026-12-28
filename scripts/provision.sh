#!/usr/bin/env bash
# Uso pela pipeline: bash scripts/provision.sh plan|apply
#   plan   mostra as mudancas do banco, sem criar nem alterar recursos (branch homolog)
#   apply  cria ou atualiza o banco (branch main)
set -euo pipefail
mode=${1:-}
[[ "$mode" == plan || "$mode" == apply ]] || { echo 'Uso: provision.sh plan|apply' >&2; exit 1; }
: "${EXPECTED_ACCOUNT_ID:?Informe o ID da conta esperada}"
[[ "${TF_VAR_db_password:-}" =~ ^[A-Za-z0-9_-]{16,}$ ]] || {
  echo 'Configure o Secret AWS_DB_PASSWORD com 16+ letras, numeros, _ ou -.' >&2
  exit 1
}
export AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=""
export TF_VAR_cluster_name="${CLUSTER_NAME:-oficina-academy}"
[[ $(aws sts get-caller-identity --query Account --output text) == "$EXPECTED_ACCOUNT_ID" ]] || {
  echo 'Credenciais de outra conta; interrompido.' >&2
  exit 1
}
source scripts/terraform-safe-apply.sh

clusters=$(aws eks list-clusters --output json)
if ! jq -e --arg name "$TF_VAR_cluster_name" '.clusters | index($name) != null' <<< "$clusters" > /dev/null; then
  echo "Cluster $TF_VAR_cluster_name nao encontrado. Execute antes o repositorio infra-oficina-k8s." >&2
  exit 1
fi

# O bucket de estados e criado por infra-oficina-k8s.
terraform -chdir=terraform init -input=false -reconfigure \
  -backend-config="bucket=oficina-tfstate-$EXPECTED_ACCOUNT_ID-us-east-1" \
  -backend-config='key=infra-db/terraform.tfstate' \
  -backend-config='region=us-east-1' -backend-config='encrypt=true' \
  -backend-config='use_lockfile=true' \
  -backend-config="allowed_account_ids=[\"$EXPECTED_ACCOUNT_ID\"]"
state=$(state_addresses terraform)
if [[ -n "$state" ]]; then verify_state_account terraform "$EXPECTED_ACCOUNT_ID"; fi
databases=$(aws rds describe-db-instances --output json)
if ! grep -Fxq 'aws_db_instance.oficina' <<< "$state" &&
  jq -e --arg name "$TF_VAR_cluster_name-postgres" 'any(.DBInstances[]; .DBInstanceIdentifier == $name)' <<< "$databases" > /dev/null; then
  echo 'Ja existe um banco com esse nome fora do estado deste repositorio. Remova o antigo ou importe-o antes de continuar.' >&2
  exit 1
fi

if [[ "$mode" == plan ]]; then
  safe_plan terraform
  echo 'Somente plano: nada foi criado ou alterado.'
else
  safe_apply terraform
  echo 'Banco pronto. Proximo passo: deploy do repositorio pos-fiap-oficina-mecanica.'
fi

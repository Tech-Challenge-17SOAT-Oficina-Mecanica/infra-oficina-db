#!/usr/bin/env bash
# Testes sem AWS: comandos simulados, com jq real para as regras de protecao.
set -euo pipefail
test_dir=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$test_dir"' EXIT
mkdir "$test_dir/bin"
export LOG="$test_dir/calls" PLAN="$test_dir/plan.json"
export FAKE_ACCOUNT=123456789012 EXPECTED_ACCOUNT_ID=123456789012 CLUSTER_NAME=oficina-academy
export TF_VAR_db_password=fake-password-123456 CLUSTERS='["oficina-academy"]' BANCOS='[]' STATE=''
cat > "$test_dir/bin/aws" <<'EOF'
#!/usr/bin/env bash
echo "aws $*" >> "$LOG"
case "$1 $2" in
  'sts get-caller-identity') echo "$FAKE_ACCOUNT" ;;
  'eks list-clusters') echo "{\"clusters\":$CLUSTERS}" ;;
  'rds describe-db-instances') echo "{\"DBInstances\":$BANCOS}" ;;
esac
EOF
cat > "$test_dir/bin/terraform" <<'EOF'
#!/usr/bin/env bash
echo "terraform $*" >> "$LOG"
case "$2 ${3:-}" in
  'state list') printf '%s' "$STATE" ;;
  'state pull') echo '{}' ;;
  'show '*) cat "$PLAN" ;;
esac
exit 0
EOF
printf '#!/usr/bin/env bash\necho "$CI_RESULTADO"\n' > "$test_dir/bin/gh"
chmod +x "$test_dir/bin/"*
export PATH="$test_dir/bin:$PATH"
novo() { : > "$LOG"; }
falha() { if "$@" > /dev/null 2>&1; then echo "ERRO: deveria falhar: $*" >&2; exit 1; fi; }
sem() { if grep -Eq -- "$1" "$LOG"; then echo "ERRO: chamada inesperada: $1" >&2; exit 1; fi; }
echo '{"resource_changes":[{"type":"aws_db_instance","change":{"actions":["create"],"before":null}}]}' > "$PLAN"
antigo='[{"DBInstanceIdentifier":"oficina-academy-postgres"}]'

novo; bash scripts/provision.sh plan > /dev/null
grep -q ' plan ' "$LOG"; sem ' apply '
novo; bash scripts/provision.sh apply > /dev/null
grep -q ' apply ' "$LOG"
echo 'PASS: homolog so planeja; main aplica.'

novo; CLUSTERS='[]' falha bash scripts/provision.sh apply
sem terraform
echo 'PASS: sem cluster, o banco nao e criado.'

novo; BANCOS=$antigo falha bash scripts/provision.sh apply
sem ' apply '
novo; BANCOS=$antigo STATE=aws_db_instance.oficina bash scripts/provision.sh apply > /dev/null
echo 'PASS: banco de fora do estado bloqueia; banco do proprio estado atualiza.'

for plano in \
  '{"resource_changes":[{"type":"aws_db_instance","change":{"actions":["delete","create"],"before":{"password":"a"},"after":{"password":"a"}}}]}' \
  '{"resource_changes":[{"type":"aws_db_instance","change":{"actions":["update"],"before":{"password":"a"},"after":{"password":"b"}}}]}'; do
  echo "$plano" > "$PLAN"
  novo; falha bash scripts/provision.sh apply
  sem ' apply '
done
echo 'PASS: remocao, substituicao e troca de senha sao bloqueadas.'

novo; FAKE_ACCOUNT=999999999999 falha bash scripts/provision.sh apply
novo; TF_VAR_db_password=curta falha bash scripts/provision.sh apply
novo; falha bash scripts/provision.sh outro
sem terraform
echo 'PASS: conta, senha ou modo invalido interrompe antes do Terraform.'

export GITHUB_REPOSITORY=org/repo GITHUB_SHA=abc GITHUB_REF_NAME=main CI_TENTATIVAS=1 CI_INTERVALO=0
CI_RESULTADO=success bash scripts/aguardar-ci.sh validacao.yml > /dev/null
CI_RESULTADO=failure falha bash scripts/aguardar-ci.sh validacao.yml
echo 'PASS: deploy exige a validacao do mesmo commit.'

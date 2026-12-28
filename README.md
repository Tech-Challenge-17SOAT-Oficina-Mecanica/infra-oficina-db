# infra-oficina-db

Tudo o que é banco de dados na oficina mecânica: a instância **PostgreSQL 16 no Amazon RDS**, as **migrations** e os
dados iniciais ([ADR-001](https://github.com/Tech-Challenge-17SOAT-Oficina-Mecanica/pos-fiap-oficina-mecanica/blob/main/docs/adrs/ADR-001-aws-como-provedora-de-nuvem.md)).

## Estrutura

| Pasta | Conteúdo |
| --- | --- |
| `terraform/` | Instância RDS e rede de acesso |
| `db/migrations/` | Evolução das tabelas, com Flyway |
| `db/seeds/V900__dados_iniciais.sql` | Dados de exemplo para desenvolvimento e homologação |
| `db/seeds/producao.sql` | Primeiro acesso de produção |
| `Dockerfile.migrations` | Imagem Flyway usada no deploy |

## O que é criado na AWS

| Recurso | Configuração |
| --- | --- |
| Instância RDS | `db.t3.micro`, 20 GB, uma zona, criptografada e sem acesso público |
| Security group | Aceita a porta 5432 somente a partir do cluster EKS |
| Parameter group | Exige conexão com TLS |

```mermaid
flowchart LR
    subgraph AWS["AWS · us-east-1"]
        EKS[API no EKS] -->|5432 com TLS| RDS
        subgraph RDS["Amazon RDS · PostgreSQL 16"]
            H[(oficina_homologacao)]
            P[(oficina_producao)]
        end
    end
```

Os dois ambientes usam a mesma instância, com um banco para cada um.

## Como mudar uma tabela

1. Crie um arquivo novo em `db/migrations/`, com a próxima versão. **Nunca edite um que já foi aplicado:** o Flyway
   confere o conteúdo e interrompe o deploy.
2. Abra a pull request para a `homolog`. A CI testa as migrations e roda os testes da API com o banco novo.
3. Se a API também mudar, use o **mesmo nome de branch** no
   [`pos-fiap-oficina-mecanica`](https://github.com/Tech-Challenge-17SOAT-Oficina-Mecanica/pos-fiap-oficina-mecanica). As duas
   validações passam a usar as branches juntas. Faça o merge primeiro aqui.

O merge aqui **não aplica** a migration. Ela roda no próximo deploy da API, dentro do cluster, porque o RDS não tem acesso
público. Para aplicar logo, use **Run workflow** em `03 · Docker Build and Deploy`, no repositório da API. O deploy de
homologação usa a `homolog` daqui, e o de produção usa a `main`.

A migration deve funcionar com a versão atual e com a nova da API: durante o deploy, as duas usam o mesmo banco.

## Ordem de execução entre os repositórios

1. `infra-oficina-k8s`: cluster, bucket de estados e rede de origem.
2. **`infra-oficina-db`**: este repositório. Sem o cluster, a pipeline para com uma mensagem.
3. `pos-fiap-oficina-mecanica`: API. O deploy dela aplica as migrations daqui.
4. `app-lambda-oficina-auth`: autenticação por CPF.

## CI/CD

| Evento | O que acontece |
| --- | --- |
| Pull request | Valida workflows, scripts, Terraform e migrations e roda os testes da API, sem acessar a AWS |
| Merge na `homolog` | Mostra o plano do Terraform, sem alterar recursos |
| Merge na `main` | Aplica o Terraform |

A pipeline bloqueia planos que removem ou substituem recursos ou que trocam a senha do banco.

## Configuração

Em **Settings → Secrets and variables → Actions**, de preferência na organização:

| Tipo | Nome | Valor |
| --- | --- | --- |
| Variable | `AWS_ACCOUNT_ID` | ID de 12 dígitos da conta |
| Variable | `DEPLOY_ENABLED` | `true` para permitir o acesso à AWS. Sem ela, só as validações rodam |
| Secret | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` | Sessão do AWS Academy, renovada a cada uso |
| Secret | `AWS_DB_PASSWORD` | Senha do banco: 16 ou mais letras, números, `_` ou `-`. O deploy da API usa a mesma |

## Remoção

A instância tem proteção contra exclusão. Para removê-la, desative `db_deletion_protection`, aplique e só então
execute o `destroy`. Um snapshot final é criado; se já existir outro com o mesmo nome, troque
`final_snapshot_suffix`.

## Testes locais

```bash
bash scripts/test-provision.sh
bash scripts/test-migrations.sh       # Docker
bash scripts/test-dados-iniciais.sh   # Docker, com os outros repositórios na pasta ao lado
```

O primeiro usa AWS e Terraform simulados. O `apply` real só é verificado com as credenciais do Academy.
